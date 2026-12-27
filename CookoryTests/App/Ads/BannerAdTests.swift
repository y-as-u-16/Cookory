import Foundation
import Testing

@testable import Cookory

@MainActor
@Suite("広告を出すかどうかの判断")
struct AdsConfigurationTests {
    private func unitID(
        _ value: Any?,
        arguments: [String] = [],
        tests: Bool = false,
        debug: Bool = false,
        distribution: AppDistribution = .appStore
    ) async -> String? {
        await AdsConfiguration.bannerUnitID(
            infoValue: value,
            arguments: arguments,
            isRunningTests: tests,
            isDebugBuild: debug,
            readDistribution: { distribution }
        )
    }

    @Test("App Store 版では、設定した枠 ID で広告を出す")
    func usesConfiguredUnitOnAppStore() async {
        #expect(await unitID("unit", distribution: .appStore) == "unit")
    }

    @Test("TestFlight 版では、テスト用の枠 ID に差し替える")
    func usesTestUnitOnTestFlight() async {
        #expect(await unitID("unit", distribution: .testFlight) == AdsConfiguration.testBannerUnitID)
    }

    @Test("配布元が分からないときは広告を出さない")
    func hidesAdsWhenDistributionIsUnknown() async {
        #expect(await unitID("unit", distribution: .unknown) == nil)
    }

    @Test("Debug では配布元を調べず、設定した枠 ID を使う")
    func skipsDistributionInDebug() async {
        var reads = 0
        let id = await AdsConfiguration.bannerUnitID(
            infoValue: "unit",
            arguments: [],
            isRunningTests: false,
            isDebugBuild: true,
            readDistribution: {
                reads += 1
                return .unknown
            }
        )
        #expect(id == "unit")
        #expect(reads == 0)
    }

    @Test("テストを動かす Debug ビルドを、Debug と見分ける")
    func detectsDebugBuild() {
        #expect(AdsConfiguration.isDebugBuild)
    }

    @Test("Debug の設定に入っている枠 ID は、差し替えに使うテスト用と同じ")
    func debugConfigurationUsesTestUnit() {
        let configured = Bundle.main.object(forInfoDictionaryKey: AdsConfiguration.bannerUnitIDKey) as? String
        #expect(configured == AdsConfiguration.testBannerUnitID)
    }

    @Test("枠 ID が無いか空なら、どの配布元でも広告を出さない", arguments: [AppDistribution.appStore, .testFlight])
    func hidesAdsWithoutUnitID(distribution: AppDistribution) async {
        #expect(await unitID(nil, distribution: distribution) == nil)
        #expect(await unitID("", distribution: distribution) == nil)
    }

    @Test("ユニットテストと UI テストでは広告を出さない")
    func hidesAdsInTests() async {
        #expect(await unitID("unit", tests: true, debug: true) == nil)
        #expect(await unitID("unit", arguments: ["-disableAds"], debug: true) == nil)
    }

    @Test("デモデータでは、指定したときだけ広告を出す")
    func showsAdsInDemoOnlyWhenAsked() async {
        #expect(await unitID("unit", arguments: ["-seedDemoData"]) == nil)
        #expect(await unitID("unit", arguments: ["-seedDemoData", "-showAdsInDemo"]) == "unit")
    }
}

@Suite("広告の枠の開き方")
struct BannerAdStateTests {
    @Test("届くまでは場所を取らない")
    func closedUntilReceived() {
        #expect(BannerAdState().openHeight(reserving: nil) == 0)
    }

    @Test("届いたら広告の高さだけ開く")
    func opensToReceivedHeight() {
        #expect(BannerAdState().received(height: 80).openHeight(reserving: nil) == 80)
    }

    @Test("失敗したら閉じたままで、次に画面を開いたとき一度だけ読み直す")
    func retriesOnceAfterFailure() {
        let failed = BannerAdState().failed()
        #expect(failed.openHeight(reserving: nil) == 0)
        #expect(failed.needsRetry)
        #expect(!failed.retrying().needsRetry)
    }

    @Test("更新に失敗しても、出ている広告は残す")
    func keepsAdWhenRefreshFails() {
        let state = BannerAdState().received(height: 80).failed()
        #expect(state.openHeight(reserving: nil) == 80)
        #expect(!state.needsRetry)
    }

    @Test("場所を空けておく画面では、届く前から開いておく")
    func reservesSpaceBeforeReceived() {
        #expect(BannerAdState().openHeight(reserving: 50) == 50)
        #expect(BannerAdState().received(height: 40).openHeight(reserving: 50) == 50)
    }

    @Test("場所を空けておく画面でも、失敗したら空白を残さず、読み直しの間も閉じておく")
    func closesReservedSpaceAfterFailure() {
        let failed = BannerAdState().failed()
        #expect(failed.openHeight(reserving: 50) == 0)
        #expect(failed.retrying().openHeight(reserving: 50) == 0)
    }

    @Test("一度閉じた場所は、見ている最中には開かず、画面を開き直したときに開く")
    func reopensReservedSpaceOnReappear() {
        let late = BannerAdState().failed().retrying().received(height: 50)
        #expect(late.openHeight(reserving: 50) == 0)
        #expect(late.reappeared().openHeight(reserving: 50) == 50)
        #expect(BannerAdState().failed().reappeared().openHeight(reserving: 50) == 0)
    }
}
