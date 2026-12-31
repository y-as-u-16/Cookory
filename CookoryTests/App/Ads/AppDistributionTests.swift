import Foundation
import StoreKit
import Testing

@testable import Cookory

@MainActor
@Suite("アプリの配布元の見分け方")
struct AppDistributionTests {
    @Test("レシートのファイル名で TestFlight と App Store を見分ける")
    func distinguishesByReceiptFileName() {
        #expect(AppDistribution(receiptFileName: "sandboxReceipt") == .testFlight)
        #expect(AppDistribution(receiptFileName: "receipt") == .appStore)
    }

    @Test("レシートが無いか、知らない名前なら不明にする")
    func treatsOthersAsUnknown() {
        #expect(AppDistribution(receiptFileName: nil) == .unknown)
        #expect(AppDistribution(receiptFileName: "") == .unknown)
        #expect(AppDistribution(receiptFileName: "Receipt") == .unknown)
    }

    @Test("起動中のアプリのレシートの名前から決める")
    func readsReceiptOfRunningApp() async {
        let name = Bundle.main.appStoreReceiptURL?.lastPathComponent
        #expect(await AppDistribution.current(storeEnvironment: { nil }) == AppDistribution(receiptFileName: name))
    }

    @Test("画面のスレッドから呼んでも、読み取りは別のスレッドで行う")
    func readsOffMainThread() async {
        let distribution = await AppDistribution.current(
            receiptFileName: { Thread.isMainThread ? nil : "sandboxReceipt" },
            storeEnvironment: { nil }
        )
        #expect(distribution == .testFlight)
    }

    @Test("レシートで分からないときは、App Store の署名付きの情報で見分ける")
    func fallsBackToStoreEnvironment() async {
        for (environment, expected) in [
            (AppStore.Environment.sandbox, AppDistribution.testFlight),
            (.production, .appStore),
            (.xcode, .unknown),
        ] {
            let distribution = await AppDistribution.current(
                receiptFileName: { nil }, storeEnvironment: { environment }
            )
            #expect(distribution == expected)
        }
    }

    @Test("レシートの名前が想定外でも、署名付きの情報で見分ける")
    func fallsBackWhenReceiptNameIsUnexpected() async {
        let distribution = await AppDistribution.current(
            receiptFileName: { "renamedReceipt" }, storeEnvironment: { .production }
        )
        #expect(distribution == .appStore)
    }

    @Test("署名付きの情報も読めなければ不明のままにする")
    func staysUnknownWithoutAnySource() async {
        let distribution = await AppDistribution.current(
            receiptFileName: { nil }, storeEnvironment: { nil }
        )
        #expect(distribution == .unknown)
    }

    @Test("レシートで分かるときは、通信の要る問い合わせをしない")
    func prefersReceipt() async {
        let distribution = await AppDistribution.current(
            receiptFileName: { "receipt" },
            storeEnvironment: {
                Issue.record("問い合わせてはいけない")
                return .sandbox
            }
        )
        #expect(distribution == .appStore)
    }
}
