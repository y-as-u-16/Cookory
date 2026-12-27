import Foundation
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
        #expect(await AppDistribution.current() == AppDistribution(receiptFileName: name))
    }

    @Test("画面のスレッドから呼んでも、読み取りは別のスレッドで行う")
    func readsOffMainThread() async {
        let distribution = await AppDistribution.current {
            Thread.isMainThread ? nil : "sandboxReceipt"
        }
        #expect(distribution == .testFlight)
    }
}
