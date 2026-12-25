import SwiftUI

/// 作った回数を点で表す。9 個を超えたら数字も添える。
struct CookCountDots: View {
    let count: Int

    static let maximumDots = 9
    private static let columns = 3
    @ScaledMetric(relativeTo: .caption) private var size: CGFloat = 8

    var body: some View {
        let rows = Self.rows(for: count)
        VStack(alignment: .leading, spacing: size / 2) {
            if count > Self.maximumDots {
                Text(L10n.cookCount(count)).appFont(.subheadline, weight: .bold).lineLimit(1).minimumScaleFactor(0.6)
            }
            ForEach(rows.indices, id: \.self) { row in
                HStack(spacing: size / 2) {
                    ForEach(0..<rows[row], id: \.self) { _ in
                        Circle().frame(width: size, height: size)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L10n.cookCount(count)))
    }

    /// 段ごとの点の数。
    static func rows(for count: Int) -> [Int] {
        let shown = min(max(count, 0), maximumDots)
        return stride(from: 0, to: shown, by: columns).map { min(shown - $0, columns) }
    }
}
