import Observation
import OSLog

/// 広告を読み込む前に、ヨーロッパなどの同意 → 追跡の確認の順で済ませる。済むまでは画面に枠 ID を渡さない。
@MainActor
@Observable
final class AdsGate {
    /// nil の間、画面は広告を出さない。
    private(set) var bannerUnitID: String?
    /// 同意を後から変えられるようにする義務がある地域だけ true。
    private(set) var showsPrivacyOptions = false

    @ObservationIgnored private let client: AdsConsentClient
    @ObservationIgnored private let resolveUnitID: @MainActor () async -> String?
    /// 同時に呼ばれても調べるのは一度だけにするため、結果でなく Task を持つ。
    @ObservationIgnored private lazy var configuredUnitID = Task { await resolveUnitID() }
    @ObservationIgnored private var isPreparing = false
    @ObservationIgnored private var hasStartedAds = false
    /// 起動した直後の一時的な圏外から戻るのを待つ間隔。長く戻らなければ、次にホームを開いたときに任せる。
    static let retryDelays: [Duration] = [.seconds(5), .seconds(15), .seconds(60)]
    private static let logger = Logger(subsystem: "Cookory", category: "Ads")

    /// - Parameter resolveUnitID: 広告を出さないときは nil を返す。
    init(client: AdsConsentClient, resolveUnitID: @escaping @MainActor () async -> String?) {
        self.client = client
        self.resolveUnitID = resolveUnitID
    }

    func mayPrompt() async -> Bool {
        await configuredUnitID.value != nil && !client.hasAnsweredTracking()
    }

    /// 圏外で始めた初回起動では、ホームを離れない限りきっかけが変わらない。開いたままでも許可画面に進めるようやり直す。
    /// - Parameter wait: 呼び出し元が取り消されたら投げること。
    func prepareWithRetries(
        canInterrupt: @escaping @MainActor () -> Bool,
        wait: @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) async {
        // 確認の画面が出ると、呼び出し元の task は取り消される。始めた確認は最後まで進める。
        await Task { await prepare(canInterrupt: canInterrupt) }.value
        guard await configuredUnitID.value != nil else { return }
        for delay in Self.retryDelays {
            guard bannerUnitID == nil, !Task.isCancelled else { return }
            do { try await wait(delay) } catch { return }
            await Task { await prepare(canInterrupt: canInterrupt) }.value
        }
    }

    /// 入力中に確認を割り込ませないため、割り込めない場面では途中でやめる。割り込めるようになったら呼び直す。
    func prepare(canInterrupt: @MainActor () -> Bool) async {
        guard let unitID = await configuredUnitID.value, bannerUnitID == nil, !isPreparing else { return }
        isPreparing = true
        defer { isPreparing = false }
        do {
            try await client.updateConsentInfo()
            showsPrivacyOptions = client.requiresPrivacyOptions()
            let presentForm = try await client.loadRequiredConsentForm()
            guard canInterrupt() else { return }
            try await presentForm?()
        } catch {
            // 圏外などで失敗しても、前回までの同意が残っていれば広告は出せる。出せないときは次の機会にやり直す。
            Self.logger.notice("Consent update failed: \(error.localizedDescription, privacy: .public)")
        }
        guard canInterrupt() else { return }
        await requestTrackingIfConsented()
        applyConsent(unitID: unitID)
    }

    /// 圏外などで `prepare` が済んでいない人も同意を変えられるよう、設定を開いたときに状態だけ確かめる。
    func refreshPrivacyOptions() async {
        guard await configuredUnitID.value != nil, bannerUnitID == nil, !isPreparing else { return }
        do {
            try await client.updateConsentInfo()
        } catch {
            Self.logger.notice("Consent refresh failed: \(error.localizedDescription, privacy: .public)")
        }
        showsPrivacyOptions = client.requiresPrivacyOptions()
    }

    func presentPrivacyOptions() async throws {
        let unitID = await configuredUnitID.value
        defer { applyConsent(unitID: unitID) }
        try await client.presentPrivacyOptions()
        guard unitID != nil else { return }
        await requestTrackingIfConsented()
    }

    private var needsTrackingAnswer: Bool {
        client.allowsTrackingRequest() && !client.hasAnsweredTracking()
    }

    private func requestTrackingIfConsented() async {
        guard client.canRequestAds(), needsTrackingAnswer else { return }
        await client.requestTracking()
    }

    private func applyConsent(unitID: String?) {
        showsPrivacyOptions = client.requiresPrivacyOptions()
        // アプリが前面に無いと、追跡の確認は出ないまま終わる。答えが無いうちは始めず、次の機会に聞き直す。
        guard let unitID, client.canRequestAds(), !needsTrackingAnswer else {
            bannerUnitID = nil
            return
        }
        if !hasStartedAds {
            hasStartedAds = true
            client.startAds()
        }
        bannerUnitID = unitID
    }
}
