import CoreGraphics
import Foundation

/// 月のまとめの、SNS へ投稿する画像を描く。写真を格子に並べる。
nonisolated struct MonthShareImageRenderer: Sendable {
    /// これより増やすと、スマホの画面で何の料理か分からない大きさになる。
    static let photoLimit = 9

    private static let gridGap: CGFloat = 28
    private static let photoGap: CGFloat = 56
    private static let topDishSize: CGFloat = 44

    nonisolated struct Content: Sendable {
        let month: String
        let headline: String
        let topDish: String?
        let photos: [Data]
    }

    func render(_ content: Content) throws -> Data {
        let photos = content.photos.prefix(Self.photoLimit)
            .compactMap { ShareCanvas.decode($0, photoSize: Self.photoSize(count: content.photos.count)) }
        let canvas = try ShareCanvas(tint: photos.first.map(CardTint.init(image:)) ?? .neutral)
        let lines = Self.lines(for: content)

        let textHeight = ShareCanvas.textHeight(of: lines)
        let rows = Self.rows(count: photos.count)
        let photoSize = min(
            Self.photoSize(count: photos.count),
            Self.photoSize(rows: rows.count, fitting: ShareCanvas.safeHeight - textHeight - Self.photoGap)
        )
        let gridHeight = CGFloat(rows.count) * (photoSize + Self.gridGap) - Self.gridGap
        let used = gridHeight + Self.photoGap + textHeight
        let top = ShareCanvas.height - ShareCanvas.safeTop - (ShareCanvas.safeHeight - used) / 2

        for (row, indices) in rows.enumerated() {
            let rowWidth = CGFloat(indices.count) * (photoSize + Self.gridGap) - Self.gridGap
            for (column, index) in indices.enumerated() {
                canvas.drawPhoto(photos.isEmpty ? nil : photos[index], in: CGRect(
                    x: (ShareCanvas.width - rowWidth) / 2 + CGFloat(column) * (photoSize + Self.gridGap),
                    y: top - CGFloat(row) * (photoSize + Self.gridGap) - photoSize,
                    width: photoSize, height: photoSize
                ))
            }
        }
        canvas.draw(lines, below: top - gridHeight - Self.photoGap)
        return try canvas.png()
    }

    /// 文に入れる前に名前だけを切る。文ごと切ると、末尾の回数が消える。
    static func fittedDishName(_ name: String) -> String {
        ShareCanvas.truncated(name, size: topDishSize, isBold: false, maxLines: 1)
    }

    /// 段ごとの写真の番号。最後の段が 1 枚だけ余らないよう、4 枚までは 2 列にする。
    static func rows(count: Int) -> [Range<Int>] {
        let count = max(count, 1)
        let columns = columns(count: count)
        return stride(from: 0, to: count, by: columns).map { $0..<min($0 + columns, count) }
    }

    /// 横に並べたときの 1 枚の大きさ。
    static func photoSize(count: Int) -> CGFloat {
        let columns = CGFloat(columns(count: count))
        return (ShareCanvas.photoWidth - gridGap * (columns - 1)) / columns
    }

    private static func columns(count: Int) -> Int {
        switch count {
        case ...1: 1
        case ...4: 2
        default: 3
        }
    }

    private static func photoSize(rows: Int, fitting height: CGFloat) -> CGFloat {
        (height - gridGap * CGFloat(rows - 1)) / CGFloat(rows)
    }

    private static func lines(for content: Content) -> [ShareCanvas.Line] {
        [
            ShareCanvas.Line(text: content.month, size: 84, isBold: true),
            ShareCanvas.Line(text: content.headline, size: 52, spacing: 28),
            content.topDish.map {
                ShareCanvas.Line(text: $0, size: topDishSize, alpha: 0.8, spacing: 22)
            },
            ShareCanvas.signature,
        ].compactMap(\.self)
    }
}
