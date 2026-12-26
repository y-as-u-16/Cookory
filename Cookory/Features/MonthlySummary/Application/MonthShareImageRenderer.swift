import CoreGraphics
import Foundation

/// 月のまとめの、SNS へ投稿する画像を描く。写真を丸い皿にして並べる。
struct MonthShareImageRenderer: Sendable {
    /// これより増やすと、スマホの画面で何の料理か分からない大きさになる。
    static let photoLimit = 9

    private static let plateGap: CGFloat = 28
    private static let photoGap: CGFloat = 56
    private static let maxTopDishLines = 2
    private static let topDishSize: CGFloat = 44

    struct Content: Sendable {
        let month: String
        let headline: String
        let topDish: String?
        let photos: [Data]
    }

    func render(_ content: Content) throws -> Data {
        let photos = content.photos.prefix(Self.photoLimit)
            .compactMap { ShareCanvas.decode($0, plateSize: Self.plateSize(count: content.photos.count)) }
        let canvas = try ShareCanvas(tint: photos.first.map(CardTint.init(image:)) ?? .neutral)
        let lines = Self.lines(for: content)

        let textHeight = ShareCanvas.textHeight(of: lines)
        let rows = Self.rows(count: photos.count)
        let plateSize = min(
            Self.plateSize(count: photos.count),
            Self.plateSize(rows: rows.count, fitting: ShareCanvas.safeHeight - textHeight - Self.photoGap)
        )
        let gridHeight = CGFloat(rows.count) * (plateSize + Self.plateGap) - Self.plateGap
        let used = gridHeight + Self.photoGap + textHeight
        let top = ShareCanvas.height - ShareCanvas.safeTop - (ShareCanvas.safeHeight - used) / 2

        for (row, indices) in rows.enumerated() {
            let rowWidth = CGFloat(indices.count) * (plateSize + Self.plateGap) - Self.plateGap
            for (column, index) in indices.enumerated() {
                canvas.drawPlate(photos.isEmpty ? nil : photos[index], in: CGRect(
                    x: (ShareCanvas.width - rowWidth) / 2 + CGFloat(column) * (plateSize + Self.plateGap),
                    y: top - CGFloat(row) * (plateSize + Self.plateGap) - plateSize,
                    width: plateSize, height: plateSize
                ))
            }
        }
        canvas.draw(lines, below: top - gridHeight - Self.photoGap)
        return try canvas.png()
    }

    /// 段ごとの写真の番号。最後の段が 1 枚だけ余らないよう、4 枚までは 2 列にする。
    static func rows(count: Int) -> [Range<Int>] {
        let count = max(count, 1)
        let columns = columns(count: count)
        return stride(from: 0, to: count, by: columns).map { $0..<min($0 + columns, count) }
    }

    /// 横に並べたときの 1 枚の大きさ。
    static func plateSize(count: Int) -> CGFloat {
        let columns = CGFloat(columns(count: count))
        return (ShareCanvas.photoWidth - plateGap * (columns - 1)) / columns
    }

    private static func columns(count: Int) -> Int {
        switch count {
        case ...1: 1
        case ...4: 2
        default: 3
        }
    }

    private static func plateSize(rows: Int, fitting height: CGFloat) -> CGFloat {
        (height - plateGap * CGFloat(rows - 1)) / CGFloat(rows)
    }

    private static func lines(for content: Content) -> [ShareCanvas.Line] {
        [
            ShareCanvas.Line(text: content.month, size: 84, isBold: true),
            ShareCanvas.Line(text: content.headline, size: 52, spacing: 28),
            content.topDish.map {
                ShareCanvas.Line(
                    text: ShareCanvas.truncated(
                        $0, size: topDishSize, isBold: false, maxLines: maxTopDishLines
                    ),
                    size: topDishSize, alpha: 0.8, spacing: 22
                )
            },
            ShareCanvas.signature,
        ].compactMap(\.self)
    }
}
