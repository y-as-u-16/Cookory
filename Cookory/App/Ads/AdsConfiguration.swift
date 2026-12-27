/// 広告を出すかどうかと、どの枠 ID で出すかはここだけで決める。nil なら、確認も広告も余白も出ない。
enum AdsConfiguration {
    static let bannerUnitIDKey = "CookoryAdMobBannerUnitID"
    /// Google が公開しているテスト用の枠 ID。
    /// https://developers.google.com/admob/ios/test-ads
    static let testBannerUnitID = "ca-app-pub-3940256099942544/2435281174"

    static var isDebugBuild: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    static func bannerUnitID(
        infoValue: Any?,
        arguments: [String],
        isRunningTests: Bool,
        isDebugBuild: Bool,
        readDistribution: () async -> AppDistribution
    ) async -> String? {
        guard !isRunningTests, !arguments.contains("-disableAds") else { return nil }
        // デモデータはストア画像の撮影に使うため、既定では広告を出さない。
        guard !arguments.contains("-seedDemoData") || arguments.contains("-showAdsInDemo") else { return nil }
        guard let unitID = infoValue as? String, !unitID.isEmpty else { return nil }
        guard !isDebugBuild else { return unitID }
        return switch await readDistribution() {
        case .testFlight: testBannerUnitID
        case .appStore: unitID
        // 本番用だと自分の表示が無効なトラフィックになりえ、テスト用だと利用者に見えてしまう。
        case .unknown: nil
        }
    }
}
