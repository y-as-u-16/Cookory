import GoogleMobileAds
import SwiftUI

/// 画面に置く広告の枠。届かないときは余白も含めて場所を取らない。
/// 同じ画面のスクロールする部分に `loadsBannerAd(_:when:)` を付けて使う。
struct BannerAdSlot: View {
    let loader: BannerAdLoader

    var body: some View {
        if let banner = loader.banner, loader.openHeight > 0 {
            VStack(spacing: 6) {
                // 写真の並ぶ画面では、料理のカードと見分けにくい。
                Text(L10n.adLabel)
                    .appFont(.caption2)
                    .foregroundStyle(.secondary)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .opacity(loader.hasAd ? 1 : 0)
                BannerAdRepresentable(banner: banner)
                    .frame(width: banner.adSize.size.width, height: loader.openHeight)
            }
            .frame(maxWidth: .infinity)
            // 前後のカードやボタンと押し間違えないよう、画面側の間隔に足して離す。
            .padding(.vertical, 8)
            .accessibilityHidden(!loader.hasAd)
        }
    }
}

private struct BannerAdRepresentable: UIViewRepresentable {
    let banner: BannerView

    func makeUIView(context: Context) -> UIView { UIView() }

    func updateUIView(_ container: UIView, context: Context) {
        guard banner.superview !== container else { return }
        container.subviews.forEach { $0.removeFromSuperview() }
        container.addSubview(banner)
    }
}

extension View {
    /// - Parameter isNeeded: 枠を置かない状態（記録が 0 件など）では false にし、読み込みの通信もしない。
    func loadsBannerAd(_ loader: BannerAdLoader, when isNeeded: Bool = true) -> some View {
        modifier(BannerAdLoading(loader: loader, isNeeded: isNeeded))
    }
}

private struct BannerAdLoading: ViewModifier {
    /// 画面の左右の余白。カードと端をそろえる。
    private static let screenMargin: CGFloat = 16

    @Environment(AdsGate.self) private var adsGate
    @State private var screenWidth: CGFloat = 0
    let loader: BannerAdLoader
    let isNeeded: Bool

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { screenWidth = $0 }
            .onChange(of: source, initial: true) { _, source in loader.update(source: source) }
            .onAppear { loader.reappear() }
    }

    private var source: BannerAdLoader.Source? {
        let width = screenWidth - Self.screenMargin * 2
        guard isNeeded, let unitID = adsGate.bannerUnitID, width > 0 else { return nil }
        return .init(unitID: unitID, width: width)
    }
}
