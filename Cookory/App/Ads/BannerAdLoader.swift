import GoogleMobileAds
import Observation
import OSLog

/// 画面1つ分の広告。画面外に出た行は捨てられ、置いたままだと戻るたびに読み直すため、広告は画面の側で持つ。
@MainActor
@Observable
final class BannerAdLoader: NSObject {
    private(set) var banner: BannerView?
    private var state = BannerAdState()

    @ObservationIgnored private let maxHeight: CGFloat
    @ObservationIgnored private let reservesSpace: Bool
    @ObservationIgnored private let request: @MainActor (BannerView) -> Void
    @ObservationIgnored private var source: Source?
    private static let logger = Logger(subsystem: "Cookory", category: "Ads")

    struct Source: Equatable {
        let unitID: String
        let width: CGFloat
    }

    /// - Parameter reservesSpace: 届いたときに下の行が動くと押し間違える画面では、最初から場所を空けておく。
    /// - Parameter request: テストで通信させないための差し替え口。
    init(
        maxHeight: CGFloat = 100,
        reservesSpace: Bool = false,
        request: @escaping @MainActor (BannerView) -> Void = { $0.load(Request()) }
    ) {
        self.maxHeight = maxHeight
        self.reservesSpace = reservesSpace
        self.request = request
    }

    /// 0 のときは、区切りごと出さない。
    var openHeight: CGFloat {
        banner == nil ? 0 : state.openHeight(reserving: reservesSpace ? maxHeight : nil)
    }

    var hasAd: Bool { state.height > 0 }

    func update(source: Source?) {
        guard source != self.source else { return }
        self.source = source
        state = BannerAdState()
        load()
    }

    func reappear() {
        state = state.reappeared()
        guard state.needsRetry else { return }
        state = state.retrying()
        load()
    }

    private func load() {
        guard let source else {
            banner = nil
            return
        }
        let banner = BannerView(adSize: inlineAdaptiveBanner(width: source.width, maxHeight: maxHeight))
        banner.adUnitID = source.unitID
        banner.delegate = self
        self.banner = banner
        request(banner)
    }
}

extension BannerAdLoader: BannerViewDelegate {
    func bannerViewDidReceiveAd(_ bannerView: BannerView) {
        guard bannerView === banner else { return }
        let size = bannerView.adSize.size
        bannerView.frame.size = size
        Self.logger.info("Banner loaded, height \(size.height)")
        state = state.received(height: size.height)
    }

    func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: any Error) {
        guard bannerView === banner else { return }
        Self.logger.notice("Banner failed: \(error.localizedDescription, privacy: .public)")
        state = state.failed()
    }
}
