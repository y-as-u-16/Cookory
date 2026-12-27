import Foundation

/// 追跡の確認を出してよい相手かどうか。ヨーロッパの同意を断った人には、続けて追跡を聞かない。
/// https://developers.google.com/admob/ios/privacy/gdpr
enum TrackingEligibility {
    static func allowsRequest(gdprApplies: Int?, purposeConsents: String?) -> Bool {
        guard gdprApplies == 1 else { return true }
        // 先頭が目的1「端末の情報の保存と読み取り」。IDFA の利用はこれに当たる。
        return purposeConsents?.first == "1"
    }
}

extension TrackingEligibility {
    /// UMP が同意の結果を書き込む、業界共通（IAB TCF v2）のキーを読む。
    static func allowsRequest(in defaults: UserDefaults) -> Bool {
        allowsRequest(
            gdprApplies: defaults.object(forKey: "IABTCF_gdprApplies") as? Int,
            purposeConsents: defaults.string(forKey: "IABTCF_PurposeConsents")
        )
    }
}
