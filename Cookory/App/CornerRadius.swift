import CoreGraphics

/// 角丸の段階。値を画面ごとに決めると、同じ役割の要素で半径がばらつく。
///
/// 要素の大きさに比例させる。小さい面に大きな角丸を当てると輪郭が溶ける。
nonisolated enum CornerRadius {
    /// 一覧の小さなサムネイル（56〜72pt）。
    static let thumbnail: CGFloat = 8

    /// チップやバッジなど、文字を囲む小さな面。
    static let chip: CGFloat = 10

    /// カード。
    static let card: CGFloat = 14

    /// 画面幅に近い大きさで見せる写真。
    static let hero: CGFloat = 20

    /// 画面幅いっぱいの、色のついた面。
    static let panel: CGFloat = 28

    /// 図鑑の番号つきカード。
    static let dishCard: CGFloat = 22

    /// 料理の写真。`side` は短い方の辺。
    static func photo(side: CGFloat) -> CGFloat {
        min(max(side * 0.14, 6), hero)
    }
}
