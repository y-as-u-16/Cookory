import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import Cookory

struct CardTintTests {
    private static let readableContrast = 7.0
    private static let demoPhotos = [
        "karaage-3-a", "nikujaga", "salmon-foil", "dashimaki",
        "keema-curry-a", "tonjiru", "hamburg-steak", "buri-daikon",
    ]

    private func solid(
        red: Double, green: Double, blue: Double, width: Int = 80, height: Int = 60
    ) throws -> CGImage {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(srgbRed: red, green: green, blue: blue, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try #require(context.makeImage())
    }

    private func demoPhoto(_ name: String) throws -> CGImage {
        let url = DemoDataSeeder.defaultPhotosDirectory.appendingPathComponent("\(name).jpg")
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        return try #require(CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 400,
        ] as CFDictionary))
    }

    private func hue(of image: CGImage) -> Double? { CardTint(image: image).hue }

    @Test(arguments: [false, true])
    func どの色合いでも文字が読める(isDark: Bool) {
        let tints = [CardTint.neutral] + (0..<360).map { CardTint(hue: Double($0)) }

        for tint in tints {
            let contrast = tint.rgb(isDark: isDark).contrast(with: AppColor.cardInkRGB)
            #expect(contrast >= Self.readableContrast, "hue \(String(describing: tint.hue))")
        }
    }

    @Test func 真っ暗な写真は色を付けない() throws {
        #expect(CardTint(image: try solid(red: 0.02, green: 0.01, blue: 0.01)) == .neutral)
    }

    @Test func 白黒の写真は色を付けない() throws {
        #expect(CardTint(image: try solid(red: 0.6, green: 0.6, blue: 0.6)) == .neutral)
    }

    @Test func 一画素の写真でも落ちない() throws {
        #expect(CardTint(image: try solid(red: 0, green: 0, blue: 1, width: 1, height: 1)).hue != nil)
    }

    @Test func 緑の写真は緑に青い写真は青になる() throws {
        let green = try #require(try hue(of: solid(red: 0.3, green: 0.6, blue: 0.2)))
        let blue = try #require(try hue(of: solid(red: 0.2, green: 0.3, blue: 0.7)))

        #expect((110...160).contains(green))
        #expect((240...290).contains(blue))
    }

    @Test func 同じ写真からは同じ色になる() throws {
        let photo = try demoPhoto("karaage-3-a")

        #expect(CardTint(image: photo) == CardTint(image: photo))
    }

    /// 料理の写真は茶〜橙に寄る。広げないと、図鑑が 1 色に見える。
    @Test func 料理写真どうしで色が分かれる() throws {
        let hues = try Self.demoPhotos.map { name in
            try #require(try hue(of: demoPhoto(name)))
        }

        let highest = try #require(hues.max())
        let lowest = try #require(hues.min())
        #expect(highest - lowest >= 60)
    }
}

struct CookCountDotsTests {
    @Test(arguments: [
        (0, []), (1, [1]), (3, [3]), (4, [3, 1]), (9, [3, 3, 3]), (10, [3, 3, 3]), (500, [3, 3, 3]),
        (-1, []),
    ] as [(Int, [Int])])
    func 三つずつ段に分け九個で止める(count: Int, expected: [Int]) {
        #expect(CookCountDots.rows(for: count) == expected)
    }
}

struct OKLCHTests {
    @Test func 白と黒のコントラストは21になる() {
        let white = OKLCH.RGB(red: 1, green: 1, blue: 1)
        let black = OKLCH.RGB(red: 0, green: 0, blue: 0)

        #expect(abs(white.contrast(with: black) - 21) < 0.01)
        #expect(white.contrast(with: black) == black.contrast(with: white))
    }

    @Test func 色を変換して戻すと同じ色になる() {
        let lab = OKLCH.lab(red: 0.8, green: 0.5, blue: 0.3)
        let hue = atan2(lab.b, lab.a) * 180 / .pi
        let rgb = OKLCH.rgb(lightness: lab.lightness, chroma: lab.chroma, hue: hue)

        #expect(abs(rgb.red - 0.8) < 0.001)
        #expect(abs(rgb.green - 0.5) < 0.001)
        #expect(abs(rgb.blue - 0.3) < 0.001)
    }
}
