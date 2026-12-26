import CoreGraphics
import Foundation

/// 料理 1 品の、SNS へ投稿する画像を描く。
nonisolated struct ShareImageRenderer: Sendable {
    /// 名前とメモの行数の上限。際限なく伸ばすと、写真に残る高さが無くなる。
    static let maxNameLines = 3
    static let maxSublineLines = 2

    static let nameSize: CGFloat = 104
    static let sublineSize: CGFloat = 44

    private static let photoGap: CGFloat = 48

    nonisolated struct Content: Sendable {
        /// 図鑑の番号。
        var number: Int?
        let dishName: String
        /// 「12回作りました」のような、数ではなく物語になる一文。
        let headline: String
        let subline: String?
        let photo: Data?
    }

    func render(_ content: Content) throws -> Data {
        let photo = content.photo.flatMap {
            ShareCanvas.decode($0, plateSize: ShareCanvas.photoWidth)
        }
        let canvas = try ShareCanvas(tint: photo.map(CardTint.init(image:)) ?? .neutral)
        let lines = Self.lines(for: content)

        // 文字の高さを先に測り、残りを写真に充てる。写真を先に置くと
        // 文字の下に大きな余白が残って間延びする。
        let textHeight = ShareCanvas.textHeight(of: lines)
        let plateSize = min(
            ShareCanvas.safeHeight - textHeight - Self.photoGap, ShareCanvas.photoWidth
        )

        // 余った分を上下に振り分けて中央に寄せる。
        let used = plateSize + Self.photoGap + textHeight
        let photoY = ShareCanvas.height - ShareCanvas.safeTop
            - (ShareCanvas.safeHeight - used) / 2 - plateSize
        canvas.drawPlate(photo, in: CGRect(
            x: (ShareCanvas.width - plateSize) / 2, y: photoY, width: plateSize, height: plateSize
        ))
        canvas.draw(lines, below: photoY - Self.photoGap)
        return try canvas.png()
    }

    private static func lines(for content: Content) -> [ShareCanvas.Line] {
        let fitted = fitted(content)
        return [
            content.number.map { ShareCanvas.Line(text: "No.\($0)", size: 48, isBold: true) },
            ShareCanvas.Line(text: fitted.dishName, size: nameSize, isBold: true, spacing: 12),
            ShareCanvas.Line(text: fitted.headline, size: 56, spacing: 28),
            fitted.subline.map {
                ShareCanvas.Line(text: $0, size: sublineSize, alpha: 0.8, spacing: 22)
            },
            ShareCanvas.signature,
        ].compactMap(\.self)
    }

    /// 写真の高さが残るように、長い文字を省略する。
    static func fitted(_ content: Content) -> Content {
        Content(
            number: content.number,
            dishName: ShareCanvas.truncated(
                content.dishName, size: nameSize, isBold: true, maxLines: maxNameLines
            ),
            headline: content.headline,
            subline: content.subline.map {
                ShareCanvas.truncated($0, size: sublineSize, isBold: false, maxLines: maxSublineLines)
            },
            photo: content.photo
        )
    }
}
