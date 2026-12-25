import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// SNS へ投稿する画像を描く。
///
/// 9:16 の 1 枚だけ作る。Instagram ストーリーズ・LINE のトーク・TikTok が
/// この比率で、利用者にトリミングをさせないことが共有の摩擦を最も下げる。
struct ShareImageRenderer: Sendable {
    /// ストーリーズの標準サイズ。
    static let width: CGFloat = 1080
    static let height: CGFloat = 1920

    /// 上下は UI（ユーザー名・返信バー）に隠れる。右は Reels のボタン列がある。
    /// 実測値には 220〜250px の説があるため安全側の 260 を取る。
    static let safeTop: CGFloat = 260
    static let safeBottom: CGFloat = 260
    static let safeLeading: CGFloat = 72
    static let safeTrailing: CGFloat = 120

    /// 名前とメモの行数の上限。際限なく伸ばすと、写真に残る高さが無くなる。
    static let maxNameLines = 3
    static let maxSublineLines = 2

    /// iPhone に入っている丸ゴシック。英数字と ★ もこの書体で揃う。
    private static let fontName = "HiraMaruProN-W4"

    static let nameSize: CGFloat = 104
    static let sublineSize: CGFloat = 44
    static let contentWidth = width - safeLeading - safeTrailing

    /// 右の安全域を避けて、中央に置ける最大の丸。
    private static let largestPlate: CGFloat = width - safeTrailing * 2
    private static let photoGap: CGFloat = 48

    struct Content: Sendable {
        /// 図鑑の番号。
        var number: Int?
        let dishName: String
        /// 「12回作りました」のような、数ではなく物語になる一文。
        let headline: String
        let subline: String?
        let photo: Data?
    }

    func render(_ content: Content) throws -> Data {
        guard let context = CGContext(
            data: nil, width: Int(Self.width), height: Int(Self.height),
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            throw DomainError.imageStorageFailed
        }

        let photo = content.photo.flatMap(Self.decode)
        // 送り先の画面は明るさを選べないので、いつも明るいほうの色にする。
        let tint = (photo.map(CardTint.init(image:)) ?? .neutral).rgb(isDark: false)
        context.setFillColor(CGColor(srgbRed: tint.red, green: tint.green, blue: tint.blue, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: Self.width, height: Self.height))

        let lines = Self.lines(for: content, width: Self.contentWidth)
        let safeHeight = Self.height - Self.safeTop - Self.safeBottom

        // 文字の高さを先に測り、残りを写真に充てる。写真を先に置くと
        // 文字の下に大きな余白が残って間延びする。
        let textHeight = lines.reduce(0) { $0 + $1.spacing + measure($1, width: Self.contentWidth) }
        let plateSize = min(safeHeight - textHeight - Self.photoGap, Self.largestPlate)

        // 余った分を上下に振り分けて中央に寄せる。
        let used = plateSize + Self.photoGap + textHeight
        let photoY = Self.height - Self.safeTop - (safeHeight - used) / 2 - plateSize
        drawPhoto(photo, in: context, rect: CGRect(
            x: (Self.width - plateSize) / 2, y: photoY, width: plateSize, height: plateSize
        ))

        var cursor = photoY - Self.photoGap
        for line in lines {
            cursor = draw(line, in: context, at: cursor - line.spacing, width: Self.contentWidth)
        }

        guard let image = context.makeImage() else { throw DomainError.imageStorageFailed }
        return try Self.encode(image)
    }

    /// 上から順に並べる文字。
    struct Line {
        let text: String
        let size: CGFloat
        var isBold = false
        var alpha: CGFloat = 1

        /// 前の行との間。
        var spacing: CGFloat = 0
    }

    static func lines(for content: Content, width: CGFloat) -> [Line] {
        let fitted = fitted(content, width: width)
        return [
            content.number.map { Line(text: "No.\($0)", size: 48, isBold: true) },
            Line(text: fitted.dishName, size: nameSize, isBold: true, spacing: 12),
            Line(text: fitted.headline, size: 56, spacing: 28),
            fitted.subline.map { Line(text: $0, size: sublineSize, alpha: 0.8, spacing: 22) },
            // ブランドは主張ではなく署名。小さく、文字の下に置く。
            Line(text: "Cookory", size: 34, alpha: 0.6, spacing: 40),
        ].compactMap(\.self)
    }

    /// 写真の高さが残るように、長い文字を省略する。
    static func fitted(_ content: Content, width: CGFloat) -> Content {
        Content(
            number: content.number,
            dishName: truncated(
                content.dishName, width: width, size: nameSize, isBold: true, maxLines: maxNameLines
            ),
            headline: content.headline,
            subline: content.subline.map {
                truncated($0, width: width, size: sublineSize, isBold: false, maxLines: maxSublineLines)
            },
            photo: content.photo
        )
    }

    /// 上限の行数に収まる最長の長さで切り、末尾に「…」を付ける。
    private static func truncated(
        _ text: String, width: CGFloat, size: CGFloat, isBold: Bool, maxLines: Int
    ) -> String {
        func fits(_ candidate: String) -> Bool {
            lineCount(candidate, width: width, size: size, isBold: isBold) <= maxLines
        }
        guard !fits(text) else { return text }

        func shortened(to length: Int) -> String {
            text.prefix(length).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
        }
        var low = 0
        var high = text.count
        while low < high {
            let middle = (low + high + 1) / 2
            if fits(shortened(to: middle)) { low = middle } else { high = middle - 1 }
        }
        return shortened(to: low)
    }

    static func lineCount(
        _ text: String, width: CGFloat, size: CGFloat, isBold: Bool
    ) -> Int {
        let path = CGPath(
            rect: CGRect(x: 0, y: 0, width: width, height: 100_000), transform: nil
        )
        let frame = CTFramesetterCreateFrame(
            makeFramesetter(Line(text: text, size: size, isBold: isBold)),
            CFRange(location: 0, length: 0), path, nil
        )
        return CFArrayGetCount(CTFrameGetLines(frame))
    }

    // MARK: - 描画

    private static func decode(_ data: Data) -> CGImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap {
            CGImageSourceCreateThumbnailAtIndex($0, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: largestPlate * 1.5,
            ] as CFDictionary)
        }
    }

    /// 写真は丸い皿の形に切り抜く。写真が無いときは皿だけ出す。
    private func drawPhoto(_ image: CGImage?, in context: CGContext, rect: CGRect) {
        guard let image else {
            context.setFillColor(CGColor(gray: 1, alpha: 0.45))
            context.fillEllipse(in: rect)
            return
        }
        context.saveGState()
        context.addEllipse(in: rect)
        context.clip()
        // 短辺を合わせて中央を切り出す。歪ませない。
        context.draw(image, in: Self.aspectFillRect(
            imageSize: CGSize(width: image.width, height: image.height), in: rect
        ))
        context.restoreGState()
    }

    /// 縦横比を保ったまま矩形を覆う位置とサイズ。
    static func aspectFillRect(imageSize: CGSize, in rect: CGRect) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return rect }
        let scale = max(rect.width / imageSize.width, rect.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: rect.midX - size.width / 2,
            y: rect.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }

    /// 文字を組む。描画と計測で同じ結果を得るため 1 か所にまとめる。
    private static func makeFramesetter(_ line: Line) -> CTFramesetter {
        let ink = AppColor.cardInkRGB
        let color = CGColor(srgbRed: ink.red, green: ink.green, blue: ink.blue, alpha: line.alpha)
        var attributes: [CFString: Any] = [
            kCTFontAttributeName: CTFontCreateWithName(fontName as CFString, line.size, nil),
            kCTForegroundColorAttributeName: color,
        ]
        if line.isBold {
            // iPhone の丸ゴシックは 1 つの太さしか無い。輪郭を足して太らせる。
            attributes[kCTStrokeWidthAttributeName] = -4
            attributes[kCTStrokeColorAttributeName] = color
        }
        // UIKit を import せずに済ませるため CoreText の属性名を使う。
        return CTFramesetterCreateWithAttributedString(NSAttributedString(
            string: line.text,
            attributes: Dictionary(uniqueKeysWithValues: attributes.map {
                (NSAttributedString.Key($0.key as String), $0.value)
            })
        ))
    }

    private func measure(_ line: Line, width: CGFloat) -> CGFloat {
        CTFramesetterSuggestFrameSizeWithConstraints(
            Self.makeFramesetter(line), CFRange(location: 0, length: 0), nil,
            CGSize(width: width, height: .greatestFiniteMagnitude), nil
        ).height
    }

    /// - Returns: 描いたテキストの下端。次の要素の配置に使う。
    private func draw(
        _ line: Line, in context: CGContext, at top: CGFloat, width: CGFloat
    ) -> CGFloat {
        let framesetter = Self.makeFramesetter(line)
        let suggested = CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter, CFRange(location: 0, length: 0), nil,
            CGSize(width: width, height: .greatestFiniteMagnitude), nil
        )

        let rect = CGRect(
            x: Self.safeLeading, y: top - suggested.height,
            width: width, height: suggested.height
        )
        let frame = CTFramesetterCreateFrame(
            framesetter, CFRange(location: 0, length: 0),
            CGPath(rect: rect, transform: nil), nil
        )
        CTFrameDraw(frame, context)

        return rect.minY
    }

    private static func encode(_ image: CGImage) throws -> Data {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output, UTType.png.identifier as CFString, 1, nil
        ) else {
            throw DomainError.imageStorageFailed
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw DomainError.imageStorageFailed
        }
        return output as Data
    }
}
