import CoreGraphics

/// 広告が届くまで枠を開かないための状態。
struct BannerAdState: Equatable {
    private(set) var height: CGFloat = 0
    private(set) var needsRetry = false
    private var isReservationClosed = false

    /// 場所を空けておく画面でも、届かないと分かったら空白を残さず閉じる。
    func openHeight(reserving reserved: CGFloat?) -> CGFloat {
        guard let reserved else { return height }
        return isReservationClosed ? 0 : reserved
    }

    func received(height: CGFloat) -> BannerAdState {
        var next = self
        next.height = max(0, height)
        next.needsRetry = false
        return next
    }

    /// 自動更新だけが失敗したときは、前の広告が残っているので枠を閉じない。
    func failed() -> BannerAdState {
        guard height == 0 else { return self }
        var next = self
        next.needsRetry = true
        next.isReservationClosed = true
        return next
    }

    func retrying() -> BannerAdState {
        var next = self
        next.needsRetry = false
        return next
    }

    /// 一度閉じた場所は、見ている最中に開くと下の行と押し間違えるため、画面を開き直したときに開く。
    func reappeared() -> BannerAdState {
        guard height > 0 else { return self }
        var next = self
        next.isReservationClosed = false
        return next
    }
}
