import Foundation
import Testing

@testable import Cookory

@MainActor
@Suite("広告の前に確認を済ませる順番")
struct AdsGateTests {
    private struct Offline: Error {}

    @MainActor
    private final class Recorder {
        var calls: [String] = []
        var needsConsentForm = true
        var canRequestAds = true
        var hasAnsweredTracking = false
        var allowsTrackingRequest = true
        var requiresPrivacyOptions = false
        var consentError: (any Error)?
        var onFormLoaded: () -> Void = {}
        var onPrivacyOptions: () throws -> Void = {}
        var onTracking: @MainActor () async -> Bool = { true }

        var client: AdsConsentClient {
            AdsConsentClient(
                updateConsentInfo: {
                    self.calls.append("update")
                    if let error = self.consentError { throw error }
                },
                loadRequiredConsentForm: {
                    guard self.needsConsentForm else { return nil }
                    self.onFormLoaded()
                    return { self.calls.append("form") }
                },
                canRequestAds: { self.canRequestAds },
                requiresPrivacyOptions: { self.requiresPrivacyOptions },
                presentPrivacyOptions: { try self.onPrivacyOptions() },
                allowsTrackingRequest: { self.allowsTrackingRequest },
                hasAnsweredTracking: { self.hasAnsweredTracking },
                requestTracking: {
                    self.calls.append("tracking")
                    self.hasAnsweredTracking = await self.onTracking()
                },
                startAds: { self.calls.append("start") }
            )
        }
    }

    private let recorder = Recorder()

    private func makeGate(unitID: String? = "unit") -> AdsGate {
        AdsGate(client: recorder.client) { unitID }
    }

    @Test("同意、追跡の確認の順に済ませてから広告を始める")
    func asksConsentThenTrackingBeforeAds() async {
        let gate = makeGate()
        #expect(gate.bannerUnitID == nil)

        await gate.prepare(canInterrupt: { true })

        #expect(recorder.calls == ["update", "form", "tracking", "start"])
        #expect(gate.bannerUnitID == "unit")
    }

    @Test("同意の要らない地域では、追跡だけを確認する")
    func skipsConsentFormWhenNotRequired() async {
        recorder.needsConsentForm = false
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })

        #expect(recorder.calls == ["update", "tracking", "start"])
    }

    @Test("追跡に答え済みなら二度と聞かない")
    func neverAsksTrackingTwice() async {
        recorder.hasAnsweredTracking = true
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })

        #expect(await !gate.mayPrompt())
        #expect(recorder.calls == ["update", "form", "start"])
    }

    @Test("広告を出さない設定なら何も聞かない")
    func asksNothingWithoutUnitID() async {
        let gate = makeGate(unitID: nil)
        await gate.prepare(canInterrupt: { true })

        #expect(recorder.calls.isEmpty)
        #expect(gate.bannerUnitID == nil)
        #expect(await !gate.mayPrompt())
    }

    // MARK: - 枠 ID が決まるまで

    @Test("枠 ID が決まるまでは何も聞かず、広告も始めない")
    func waitsForUnitID() async {
        let (ids, continuation) = AsyncStream.makeStream(of: String.self)
        let (started, startedContinuation) = AsyncStream.makeStream(of: Void.self)
        let gate = AdsGate(client: recorder.client) {
            startedContinuation.yield()
            return await ids.first { _ in true }
        }

        let preparation = Task { await gate.prepare(canInterrupt: { true }) }
        _ = await started.first { _ in true }
        #expect(recorder.calls.isEmpty)
        #expect(gate.bannerUnitID == nil)

        continuation.yield("unit")
        await preparation.value
        #expect(recorder.calls == ["update", "form", "tracking", "start"])
        #expect(gate.bannerUnitID == "unit")
    }

    @Test("枠 ID が決まる前に二度呼ばれても、確認は一度だけ")
    func ignoresConcurrentPrepareBeforeResolution() async {
        recorder.onTracking = {
            await Task.yield()
            return true
        }
        let gate = AdsGate(client: recorder.client) {
            await Task.yield()
            return "unit"
        }
        async let first: Void = gate.prepare(canInterrupt: { true })
        async let second: Void = gate.prepare(canInterrupt: { true })
        _ = await (first, second)

        #expect(recorder.calls == ["update", "form", "tracking", "start"])
    }

    @Test("枠 ID は一度だけ調べ、同時に呼ばれても使い回す")
    func resolvesUnitIDOnce() async {
        var resolutions = 0
        let gate = AdsGate(client: recorder.client) {
            resolutions += 1
            await Task.yield()
            return "unit"
        }
        async let mayPrompt = gate.mayPrompt()
        async let refresh: Void = gate.refreshPrivacyOptions()
        async let prepare: Void = gate.prepare(canInterrupt: { true })
        _ = await (mayPrompt, refresh, prepare)

        #expect(resolutions == 1)
        #expect(gate.bannerUnitID == "unit")
    }

    @Test("同意が無い間は、追跡も聞かず広告も出さない")
    func waitsForConsent() async {
        recorder.canRequestAds = false
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })

        #expect(recorder.calls == ["update", "form"])
        #expect(gate.bannerUnitID == nil)
    }

    @Test("圏外で同意を確かめられなくても、次に開いたときやり直せる")
    func retriesAfterOffline() async {
        recorder.consentError = Offline()
        recorder.canRequestAds = false
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })
        #expect(gate.bannerUnitID == nil)

        recorder.consentError = nil
        recorder.canRequestAds = true
        await gate.prepare(canInterrupt: { true })
        #expect(gate.bannerUnitID == "unit")
    }

    @Test("圏外でも、前回の同意が残っていれば広告を出す")
    func usesPreviousConsentWhenOffline() async {
        recorder.consentError = Offline()
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })

        #expect(gate.bannerUnitID == "unit")
    }

    @Test("準備が済んだら、何度呼んでも繰り返さない")
    func preparesOnlyOnce() async {
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })
        await gate.prepare(canInterrupt: { true })

        #expect(recorder.calls == ["update", "form", "tracking", "start"])
    }

    @Test("確認の最中にもう一度呼ばれても、二重に出さない")
    func ignoresReentry() async {
        let gate = makeGate()
        var reentries = 0
        recorder.onTracking = {
            reentries += 1
            if reentries == 1 { await gate.prepare(canInterrupt: { true }) }
            return true
        }
        await gate.prepare(canInterrupt: { true })

        #expect(recorder.calls == ["update", "form", "tracking", "start"])
    }

    @Test("追跡の確認が出ずに終わったら、広告を始めず次に聞き直す")
    func asksAgainWhenTrackingPromptDidNotShow() async {
        recorder.onTracking = { false }
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })
        #expect(await gate.mayPrompt())
        #expect(gate.bannerUnitID == nil)

        recorder.onTracking = { true }
        await gate.prepare(canInterrupt: { true })
        #expect(await !gate.mayPrompt())
        #expect(gate.bannerUnitID == "unit")
    }

    // MARK: - 入力中

    @Test("入力中は確認を出さず、ホームに戻ってから聞く")
    func neverInterruptsInput() async {
        let gate = makeGate()
        await gate.prepare(canInterrupt: { false })
        #expect(recorder.calls == ["update"])
        #expect(gate.bannerUnitID == nil)

        await gate.prepare(canInterrupt: { true })
        #expect(recorder.calls == ["update", "update", "form", "tracking", "start"])
    }

    @Test("同意画面を読み込んでいる間に入力を始めたら、出さずに待つ")
    func holdsLoadedFormWhenInputBegins() async {
        var isInputting = false
        recorder.onFormLoaded = { isInputting = true }
        let gate = makeGate()
        await gate.prepare(canInterrupt: { !isInputting })

        #expect(recorder.calls == ["update"])
        #expect(gate.bannerUnitID == nil)
    }

    @Test("圏外で同意を確かめられなくても、入力中は割り込まない")
    func neverInterruptsInputWhenOffline() async {
        recorder.consentError = Offline()
        let gate = makeGate()
        await gate.prepare(canInterrupt: { false })

        #expect(recorder.calls == ["update"])
        #expect(gate.bannerUnitID == nil)
    }

    // MARK: - 同意の変更

    @Test("同意を断った人には、追跡を聞かずに広告を始める")
    func skipsTrackingWhenConsentDenied() async {
        recorder.allowsTrackingRequest = false
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })

        #expect(recorder.calls == ["update", "form", "start"])
        #expect(gate.bannerUnitID == "unit")
    }

    @Test("断った人が設定で同意し直したら、追跡を聞く")
    func asksTrackingAfterConsentChanges() async throws {
        recorder.allowsTrackingRequest = false
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })

        recorder.onPrivacyOptions = { [recorder] in recorder.allowsTrackingRequest = true }
        try await gate.presentPrivacyOptions()
        #expect(recorder.calls == ["update", "form", "start", "tracking"])
        #expect(gate.bannerUnitID == "unit")
    }

    @Test("設定の項目は、後から変えられるようにする義務がある地域だけに出す")
    func showsPrivacyOptionsOnlyWhereRequired() async {
        let optional = makeGate()
        await optional.prepare(canInterrupt: { true })
        #expect(!optional.showsPrivacyOptions)

        recorder.requiresPrivacyOptions = true
        recorder.canRequestAds = false
        let required = makeGate()
        await required.prepare(canInterrupt: { true })
        #expect(required.showsPrivacyOptions)
    }

    @Test("同意の状態が分かったら、途中でやめても設定の項目は出す")
    func showsPrivacyOptionsEvenWhenInterrupted() async {
        recorder.requiresPrivacyOptions = true
        let gate = makeGate()
        await gate.prepare(canInterrupt: { false })

        #expect(gate.showsPrivacyOptions)
        #expect(gate.bannerUnitID == nil)
    }

    @Test("記録が無く準備が始まらない人でも、設定を開いたら何も聞かずに項目を出す")
    func refreshesPrivacyOptionsWithoutAsking() async {
        recorder.requiresPrivacyOptions = true
        let gate = makeGate()
        await gate.refreshPrivacyOptions()

        #expect(gate.showsPrivacyOptions)
        #expect(recorder.calls == ["update"])
        #expect(gate.bannerUnitID == nil)
    }

    @Test("圏外でも、前回の状態から設定の項目を出す")
    func refreshesPrivacyOptionsWhenOffline() async {
        recorder.requiresPrivacyOptions = true
        recorder.consentError = Offline()
        let gate = makeGate()
        await gate.refreshPrivacyOptions()

        #expect(gate.showsPrivacyOptions)
    }

    @Test("広告を出さない設定か、準備が済んでいるなら、設定を開いても確かめ直さない")
    func skipsNeedlessRefresh() async {
        await makeGate(unitID: nil).refreshPrivacyOptions()
        #expect(recorder.calls.isEmpty)

        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })
        await gate.refreshPrivacyOptions()
        #expect(recorder.calls.filter { $0 == "update" }.count == 1)
    }

    @Test("最初の記録の前に設定で同意しても、追跡は聞かず広告も始めず、ホームに戻るまで待つ")
    func waitsForHomeEvenWhenConsentedInSettings() async throws {
        recorder.requiresPrivacyOptions = true
        let gate = makeGate()
        await gate.refreshPrivacyOptions()
        try await gate.presentPrivacyOptions()

        #expect(recorder.calls == ["update"])
        #expect(gate.showsPrivacyOptions)
        #expect(gate.bannerUnitID == nil)

        recorder.needsConsentForm = false
        await gate.prepare(canInterrupt: { true })
        #expect(recorder.calls == ["update", "update", "tracking", "start"])
        #expect(gate.bannerUnitID == "unit")
    }

    @Test("設定で同意を取り消したら広告を止め、同意し直しても開始は一度だけ")
    func followsConsentChanges() async throws {
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })
        recorder.onPrivacyOptions = { [recorder] in recorder.canRequestAds.toggle() }

        try await gate.presentPrivacyOptions()
        #expect(gate.bannerUnitID == nil)
        try await gate.presentPrivacyOptions()
        #expect(gate.bannerUnitID == "unit")
        #expect(recorder.calls.filter { $0 == "start" }.count == 1)
    }

    @Test("設定の画面が失敗しても、今の同意に合わせる")
    func followsConsentEvenWhenOptionsFail() async {
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })
        recorder.onPrivacyOptions = { [recorder] in
            recorder.canRequestAds = false
            throw Offline()
        }

        await #expect(throws: Offline.self) { try await gate.presentPrivacyOptions() }
        #expect(gate.bannerUnitID == nil)
    }
}

@Suite("追跡を聞いてよい相手")
struct TrackingEligibilityTests {
    @Test("同意の要らない地域では聞ける")
    func allowsOutsideGDPR() {
        #expect(TrackingEligibility.allowsRequest(gdprApplies: nil, purposeConsents: nil))
        #expect(TrackingEligibility.allowsRequest(gdprApplies: 0, purposeConsents: "0"))
    }

    @Test("同意の要る地域では、端末の情報の利用に同意した人にだけ聞ける")
    func requiresPurposeOneInGDPR() {
        #expect(TrackingEligibility.allowsRequest(gdprApplies: 1, purposeConsents: "10000000000"))
        #expect(!TrackingEligibility.allowsRequest(gdprApplies: 1, purposeConsents: "01111111111"))
        #expect(!TrackingEligibility.allowsRequest(gdprApplies: 1, purposeConsents: ""))
        #expect(!TrackingEligibility.allowsRequest(gdprApplies: 1, purposeConsents: nil))
    }

    @Test("端末に残った同意の結果を読み取る")
    func readsStoredConsent() throws {
        let name = "TrackingEligibilityTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }

        defaults.set(1, forKey: "IABTCF_gdprApplies")
        defaults.set("00000000000", forKey: "IABTCF_PurposeConsents")
        #expect(!TrackingEligibility.allowsRequest(in: defaults))

        defaults.set("10000000000", forKey: "IABTCF_PurposeConsents")
        #expect(TrackingEligibility.allowsRequest(in: defaults))
    }
}

@Suite("広告の準備を始めるきっかけ")
struct AdsPreparationTriggerTests {
    private func trigger(
        isActive: Bool = true, isHomeSelected: Bool = true, isAtRoot: Bool = true, isCovered: Bool = false
    ) -> AdsPreparationTrigger {
        AdsPreparationTrigger(
            isActive: isActive, isHomeSelected: isHomeSelected, isAtRoot: isAtRoot, isCovered: isCovered
        )
    }

    @Test("料理を記録していて、前面でホームを開いているときに始める")
    func startsAtActiveHome() {
        #expect(trigger().isReady(hasRecordedMeal: true))
    }

    @Test("最初の料理を記録するまでは始めない")
    func waitsForFirstMeal() {
        #expect(!trigger().isReady(hasRecordedMeal: false))
    }

    @Test("前面に無いとき、別のタブ、奥の画面、カメラや確認を重ねているときは始めない")
    func waitsUntilHomeIsVisible() {
        #expect(!trigger(isActive: false).isReady(hasRecordedMeal: true))
        for elsewhere in [trigger(isHomeSelected: false), trigger(isAtRoot: false), trigger(isCovered: true)] {
            #expect(!elsewhere.isAtHome)
            #expect(!elsewhere.isReady(hasRecordedMeal: true))
        }
    }
}
