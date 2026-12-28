import CoreGraphics
import Foundation

/// 図鑑カードの色。料理の写真から色合いだけを取り出す。
///
/// 明るさと鮮やかさは写真に関係なく固定する。暗い写真でも文字が読めることを
/// 保証するため。
nonisolated struct CardTint: Equatable, Sendable {
    /// OKLCH の色相（度）。nil は、色味がほとんど無い写真か写真なし。
    let hue: Double?

    static let neutral = CardTint(hue: nil)

    func rgb(isDark: Bool) -> OKLCH.RGB {
        let lightness = isDark ? 0.76 : 0.87
        guard let hue else {
            return OKLCH.rgb(lightness: lightness, chroma: 0.015, hue: 60)
        }
        return OKLCH.rgb(lightness: lightness, chroma: isDark ? 0.095 : 0.105, hue: hue)
    }
}

nonisolated extension CardTint {
    private static let sampleSide = 32
    private static let darkestUsableLightness = 0.12
    private static let minimumChroma = 0.02

    /// 料理の写真はほとんどが茶〜橙に寄る。そのまま使うと全部同じ色になるため、
    /// この色相からの差を広げて見分けられるようにする。
    private static let typicalFoodHue = 66.0
    private static let spreadCenter = 75.0
    private static let spreadFactor = 4.0
    private static let spreadRange = 20.0...128.0
    private static let foodHueWidth = 60.0

    init(image: CGImage) {
        self.init(hue: Self.averageHue(of: image).map(Self.spread))
    }

    static func spread(_ hue: Double) -> Double {
        let difference = (hue - typicalFoodHue + 540).truncatingRemainder(dividingBy: 360) - 180
        guard abs(difference) <= foodHueWidth else { return hue }
        let spreadHue = spreadCenter + difference * spreadFactor
        return min(max(spreadHue, spreadRange.lowerBound), spreadRange.upperBound)
    }

    /// 鮮やかな画素ほど重く見て平均する。料理は中央にあることが多いため、四隅の背景は数えない。
    private static func averageHue(of image: CGImage) -> Double? {
        guard let pixels = samples(of: image) else { return nil }
        let center = Double(sampleSide - 1) / 2
        let radius = Double(sampleSide) / 2
        var a = 0.0, b = 0.0, totalChroma = 0.0, count = 0.0

        for y in 0..<sampleSide {
            for x in 0..<sampleSide {
                let dx = Double(x) - center, dy = Double(y) - center
                guard dx * dx + dy * dy <= radius * radius else { continue }
                count += 1
                let index = (y * sampleSide + x) * 4
                let lab = OKLCH.lab(
                    red: Double(pixels[index]) / 255,
                    green: Double(pixels[index + 1]) / 255,
                    blue: Double(pixels[index + 2]) / 255
                )
                guard lab.lightness >= darkestUsableLightness else { continue }
                a += lab.a * lab.chroma
                b += lab.b * lab.chroma
                totalChroma += lab.chroma
            }
        }

        guard totalChroma / count >= minimumChroma else { return nil }
        let degrees = atan2(b, a) * 180 / .pi
        return degrees < 0 ? degrees + 360 : degrees
    }

    /// 表示と同じく、短い辺に合わせて中央を切り出してから縮める。
    private static func samples(of image: CGImage) -> [UInt8]? {
        let shortSide = min(image.width, image.height)
        let crop = CGRect(
            x: (image.width - shortSide) / 2, y: (image.height - shortSide) / 2,
            width: shortSide, height: shortSide
        )
        guard shortSide > 0, let square = image.cropping(to: crop),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var pixels = [UInt8](repeating: 0, count: sampleSide * sampleSide * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: sampleSide, height: sampleSide,
                bitsPerComponent: 8, bytesPerRow: sampleSide * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(square, in: CGRect(x: 0, y: 0, width: sampleSide, height: sampleSide))
            return true
        }
        return drawn ? pixels : nil
    }
}
