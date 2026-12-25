import SwiftUI

/// アプリの文字。英数字は SF Rounded、日本語は iPhone に入っている丸ゴシックで出す。
///
/// `.fontDesign(.rounded)` だけだと、日本語は角ゴシックのままになる。
enum AppFont {
    private static let japaneseFontName = "HiraMaruProN-W4"
    /// これより大きいと「わが家の料理図鑑」が小さい端末で切れる。
    private static let maxTitleSize: CGFloat = 40

    static func uiFont(
        _ style: UIFont.TextStyle,
        weight: UIFont.Weight? = nil,
        monospacedDigits: Bool = false,
        typeSize: DynamicTypeSize = .large
    ) -> UIFont {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(typeSize))
        let base = UIFont.preferredFont(forTextStyle: style, compatibleWith: traits)
        let size = base.pointSize
        let resolvedWeight = weight ?? base.weight
        let system = monospacedDigits
            ? UIFont.monospacedDigitSystemFont(ofSize: size, weight: resolvedWeight)
            : UIFont.systemFont(ofSize: size, weight: resolvedWeight)
        let rounded = system.fontDescriptor.withDesign(.rounded) ?? system.fontDescriptor
        let descriptor = rounded.addingAttributes([
            .cascadeList: [UIFontDescriptor(name: japaneseFontName, size: size)],
        ])
        return UIFont(descriptor: descriptor, size: size)
    }

    /// 画面の題名は SwiftUI の文字の指定が届かないため、UIKit 側で揃える。
    static func applyToNavigationBar() {
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [
            .font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(
                for: uiFont(.largeTitle, weight: .bold), maximumPointSize: maxTitleSize
            ),
        ]
        bar.titleTextAttributes = [.font: uiFont(.headline)]
    }
}

private extension UIFont {
    var weight: UIFont.Weight {
        let traits = fontDescriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any]
        return (traits?[.weight] as? CGFloat).map(UIFont.Weight.init(rawValue:)) ?? .regular
    }
}

private struct AppFontModifier: ViewModifier {
    let style: UIFont.TextStyle
    let weight: UIFont.Weight?
    let monospacedDigits: Bool

    /// 文字サイズの設定を変えたとき、その場で作り直すために読む。
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        content.font(Font(AppFont.uiFont(
            style, weight: weight, monospacedDigits: monospacedDigits, typeSize: typeSize
        )))
    }
}

extension View {
    func appFont(
        _ style: UIFont.TextStyle, weight: UIFont.Weight? = nil, monospacedDigits: Bool = false
    ) -> some View {
        modifier(AppFontModifier(style: style, weight: weight, monospacedDigits: monospacedDigits))
    }
}
