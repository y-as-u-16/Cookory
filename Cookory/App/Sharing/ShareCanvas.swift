import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// SNS へ投稿する画像の土台。大きさ、余白、文字と写真の描き方を揃える。
///
/// 9:16 の 1 枚だけ作る。Instagram ストーリーズ・LINE のトーク・TikTok が
/// この比率で、利用者にトリミングをさせないことが共有の摩擦を最も下げる。
nonisolated struct ShareCanvas {
    /// ストーリーズの標準サイズ。
    static let width: CGFloat = 1080
    static let height: CGFloat = 1920

    /// 画面いっぱいに出したときの 1pt ぶんの画素数。角の丸みをアプリの写真とそろえる。
    private static let pixelsPerPoint: CGFloat = 3

    /// 上下は UI（ユーザー名・返信バー）に隠れる。右は Reels のボタン列がある。
    /// 実測値には 220〜250px の説があるため安全側の 260 を取る。
    static let safeTop: CGFloat = 260
    static let safeBottom: CGFloat = 260
    static let safeLeading: CGFloat = 72
    static let safeTrailing: CGFloat = 120
    static let safeHeight = height - safeTop - safeBottom
    static let contentWidth = width - safeLeading - safeTrailing

    /// 右の安全域を避けて、中央に置ける写真の最大の幅。
    static let photoWidth: CGFloat = width - safeTrailing * 2

    /// ブランドは主張ではなく署名。小さく、文字の下に置く。
    static let signature = Line(text: "Cookory", size: 34, alpha: 0.6, spacing: 40)

    /// iPhone に入っている丸ゴシック。英数字と ★ もこの書体で揃う。
    private static let fontName = "HiraMaruProN-W4"

    /// 上から順に並べる文字。
    nonisolated struct Line {
        let text: String
        let size: CGFloat
        var isBold = false
        var alpha: CGFloat = 1

        /// 前の行との間。
        var spacing: CGFloat = 0
    }

    private let context: CGContext

    /// 送り先の画面は明るさを選べないので、背景はいつも明るいほうの色にする。
    init(tint: CardTint) throws {
        guard let context = CGContext(
            data: nil, width: Int(Self.width), height: Int(Self.height),
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            throw DomainError.imageStorageFailed
        }
        let color = tint.rgb(isDark: false)
        context.setFillColor(CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: Self.width, height: Self.height))
        self.context = context
    }

    func png() throws -> Data {
        guard let image = context.makeImage() else { throw DomainError.imageStorageFailed }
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

    // MARK: - 写真

    /// 出す大きさに見合う細かさで開く。
    static func decode(_ data: Data, photoSize: CGFloat) -> CGImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap {
            CGImageSourceCreateThumbnailAtIndex($0, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: photoSize * 1.5,
            ] as CFDictionary)
        }
    }

    /// 写真は角丸の正方形に切り抜く。写真が無いときは面だけ出す。
    func drawPhoto(_ image: CGImage?, in rect: CGRect) {
        let side = min(rect.width, rect.height) / Self.pixelsPerPoint
        let radius = CornerRadius.photo(side: side) * Self.pixelsPerPoint
        let shape = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        guard let image else {
            context.setFillColor(CGColor(gray: 1, alpha: 0.45))
            context.addPath(shape)
            context.fillPath()
            return
        }
        context.saveGState()
        context.addPath(shape)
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

    // MARK: - 文字

    static func textHeight(of lines: [Line]) -> CGFloat {
        lines.reduce(0) { $0 + $1.spacing + measure($1).height }
    }

    func draw(_ lines: [Line], below top: CGFloat) {
        var cursor = top
        for line in lines { cursor = draw(line, at: cursor - line.spacing) }
    }

    /// 上限の行数に収まる最長の長さで切り、末尾に「…」を付ける。
    static func truncated(
        _ text: String, width: CGFloat = contentWidth, size: CGFloat, isBold: Bool, maxLines: Int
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

    private static func measure(_ line: Line) -> CGSize {
        CTFramesetterSuggestFrameSizeWithConstraints(
            makeFramesetter(line), CFRange(location: 0, length: 0), nil,
            CGSize(width: contentWidth, height: .greatestFiniteMagnitude), nil
        )
    }

    /// - Returns: 描いたテキストの下端。次の要素の配置に使う。
    private func draw(_ line: Line, at top: CGFloat) -> CGFloat {
        let height = Self.measure(line).height
        let rect = CGRect(
            x: Self.safeLeading, y: top - height, width: Self.contentWidth, height: height
        )
        let frame = CTFramesetterCreateFrame(
            Self.makeFramesetter(line), CFRange(location: 0, length: 0),
            CGPath(rect: rect, transform: nil), nil
        )
        CTFrameDraw(frame, context)
        return rect.minY
    }
}
