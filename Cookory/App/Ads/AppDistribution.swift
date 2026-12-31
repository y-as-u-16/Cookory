import Foundation
import OSLog
import StoreKit

/// アプリをどこから入れたか。TestFlight に上げたビルドはそのまま App Store に出せるため、起動してから見分ける。
nonisolated enum AppDistribution: Equatable, Sendable {
    case testFlight
    case appStore
    case unknown

    private static let logger = Logger(subsystem: "Cookory", category: "Ads")

    init(receiptFileName: String?) {
        self = switch receiptFileName {
        case "sandboxReceipt": .testFlight
        case "receipt": .appStore
        default: .unknown
        }
    }

    init(storeEnvironment: AppStore.Environment?) {
        self = switch storeEnvironment {
        case .sandbox: .testFlight
        case .production: .appStore
        default: .unknown
        }
    }

    /// `AppTransaction` は通信やサインインが無いと失敗することがあるため、iOS 18 で非推奨でもレシートの場所を先に使う。
    /// 読み取りは数秒止まることがあり、画面のスレッドでは行わない。https://github.com/firebase/firebase-ios-sdk/issues/16726
    @concurrent
    static func current(
        receiptFileName: @Sendable () -> String? = { Bundle.main.appStoreReceiptURL?.lastPathComponent },
        storeEnvironment: @Sendable () async -> AppStore.Environment? = { await signedStoreEnvironment() }
    ) async -> AppDistribution {
        let distribution = AppDistribution(receiptFileName: receiptFileName())
        guard distribution == .unknown else { return distribution }
        return AppDistribution(storeEnvironment: await storeEnvironment())
    }

    private static func signedStoreEnvironment() async -> AppStore.Environment? {
        do {
            return try await AppTransaction.shared.payloadValue.environment
        } catch {
            logger.notice("App transaction unavailable: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
