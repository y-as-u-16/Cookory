import Foundation

/// アプリをどこから入れたか。TestFlight に上げたビルドはそのまま App Store に出せるため、起動してから見分ける。
nonisolated enum AppDistribution: Equatable, Sendable {
    case testFlight
    case appStore
    case unknown

    init(receiptFileName: String?) {
        self = switch receiptFileName {
        case "sandboxReceipt": .testFlight
        case "receipt": .appStore
        default: .unknown
        }
    }

    /// `AppTransaction` は通信やサインインが無いと失敗することがあるため、iOS 18 で非推奨でもレシートの場所を使う。
    /// 読み取りは数秒止まることがあり、画面のスレッドでは行わない。https://github.com/firebase/firebase-ios-sdk/issues/16726
    @concurrent
    static func current(
        receiptFileName: @Sendable () -> String? = { Bundle.main.appStoreReceiptURL?.lastPathComponent }
    ) async -> AppDistribution {
        AppDistribution(receiptFileName: receiptFileName())
    }
}
