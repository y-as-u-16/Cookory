import CoreGraphics
import GoogleMobileAds
import Testing

@testable import Cookory

@MainActor
@Suite("画面ごとの広告の読み込み")
struct BannerAdLoaderTests {
    private struct Offline: Error {}

    @MainActor
    private final class Requests {
        var banners: [BannerView] = []
    }

    private let requests = Requests()
    private let source = BannerAdLoader.Source(unitID: "unit", width: 320)

    private func makeLoader(reservesSpace: Bool = false) -> BannerAdLoader {
        BannerAdLoader(maxHeight: 50, reservesSpace: reservesSpace) { [requests] in
            requests.banners.append($0)
        }
    }

    private func receive(_ banner: BannerView, by loader: BannerAdLoader) {
        banner.adSize = adSizeFor(cgSize: CGSize(width: 320, height: 40))
        loader.bannerViewDidReceiveAd(banner)
    }

    @Test("同じ枠と幅なら読み直さない")
    func loadsOncePerSource() throws {
        let loader = makeLoader()
        loader.update(source: source)
        loader.update(source: source)

        #expect(requests.banners.count == 1)
        #expect(try #require(loader.banner).adUnitID == "unit")
    }

    @Test("幅が変わったら読み直し、届くまで前の高さを残さない")
    func resetsWhenSourceChanges() throws {
        let loader = makeLoader()
        loader.update(source: source)
        receive(try #require(loader.banner), by: loader)
        #expect(loader.openHeight == 40)
        #expect(loader.hasAd)

        loader.update(source: .init(unitID: "unit", width: 700))
        #expect(requests.banners.count == 2)
        #expect(loader.openHeight == 0)
        #expect(!loader.hasAd)
    }

    @Test("広告を出せなくなったら、場所を空けておく画面でも閉じる")
    func closesWithoutSource() {
        let loader = makeLoader(reservesSpace: true)
        #expect(loader.openHeight == 0)
        loader.update(source: source)
        #expect(loader.openHeight == 50)

        loader.update(source: nil)
        #expect(loader.banner == nil)
        #expect(loader.openHeight == 0)
        #expect(requests.banners.count == 1)
    }

    @Test("画面に戻ったとき、失敗した後の一度だけ読み直す")
    func reloadsOnReappearOnlyAfterFailure() throws {
        let loader = makeLoader()
        loader.update(source: source)
        loader.reappear()
        #expect(requests.banners.count == 1)

        loader.bannerView(try #require(loader.banner), didFailToReceiveAdWithError: Offline())
        loader.reappear()
        loader.reappear()
        #expect(requests.banners.count == 2)
    }

    @Test("作り直す前の広告の結果は無視する")
    func ignoresStaleBanner() throws {
        let loader = makeLoader(reservesSpace: true)
        loader.update(source: source)
        let stale = try #require(loader.banner)
        loader.update(source: .init(unitID: "unit", width: 700))

        receive(stale, by: loader)
        #expect(!loader.hasAd)
        loader.bannerView(stale, didFailToReceiveAdWithError: Offline())
        #expect(loader.openHeight == 50)
    }
}
