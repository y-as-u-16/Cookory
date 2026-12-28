import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Cookory

/// 文字が長くても、写真が見える大きさで残ること。
struct ShareImageRendererTests {
    private let contentWidth = ShareCanvas.contentWidth

    private func content(name: String, subline: String? = nil) throws -> ShareImageRenderer.Content {
        ShareImageRenderer.Content(
            number: 100, dishName: name, headline: "3回 作りました", subline: subline, photo: try redPhoto()
        )
    }

    private func bitmap(width: Int, height: Int) throws -> CGContext {
        try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
    }

    /// 背景と見分けがつく色の写真。
    private func redPhoto() throws -> Data {
        let context = try bitmap(width: 400, height: 400)
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 400, height: 400))
        let image = try #require(context.makeImage())
        let output = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(
            output, UTType.png.identifier as CFString, 1, nil
        ))
        CGImageDestinationAddImage(destination, image, nil)
        try #require(CGImageDestinationFinalize(destination))
        return output as Data
    }

    /// 画像の中央の列で、写真の赤が続く高さを数える。
    private func photoHeight(in data: Data) throws -> Int {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let context = try bitmap(width: image.width, height: image.height)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let pixels = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        return (0..<image.height).count { row in
            let offset = (row * image.width + image.width / 2) * 4
            return pixels[offset] > 200 && pixels[offset + 1] < 80 && pixels[offset + 2] < 80
        }
    }

    /// 写真のある行ごとの、赤い画素の数。
    private func photoWidths(in data: Data) throws -> [Int] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let context = try bitmap(width: image.width, height: image.height)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let pixels = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        return (0..<image.height).map { row in
            (0..<image.width).count { column in
                let offset = (row * image.width + column) * 4
                return pixels[offset] > 200 && pixels[offset + 1] < 80 && pixels[offset + 2] < 80
            }
        }.filter { $0 > 0 }
    }

    @Test(arguments: [
        String(repeating: "あ", count: DishName.maxLength),
        String(repeating: "W", count: DishName.maxLength),
        "とても長い名前の料理 " + String(repeating: "soup ", count: 15),
    ])
    func 長い料理名でも写真が残る(name: String) throws {
        let data = try ShareImageRenderer().render(try content(name: name))

        #expect(try photoHeight(in: data) > 500)
    }

    /// メモには文字数の上限が無い。改行だけでも行は増える。
    @Test(arguments: [
        String(repeating: "片栗粉を多めにした。", count: 100),
        String(repeating: "改行\n", count: 50),
    ])
    func 名前もメモも長くても写真が残る(note: String) throws {
        let name = String(repeating: "あ", count: DishName.maxLength)
        let data = try ShareImageRenderer().render(try content(name: name, subline: note))

        #expect(try photoHeight(in: data) > 500)
    }

    @Test func 長い料理名は省略記号で終わる() throws {
        let name = String(repeating: "あ", count: DishName.maxLength)

        let fitted = ShareImageRenderer.fitted(try content(name: name))

        #expect(fitted.dishName.hasSuffix("…"))
        #expect(fitted.dishName.count > 20)
        #expect(ShareCanvas.lineCount(
            fitted.dishName, width: contentWidth, size: ShareImageRenderer.nameSize, isBold: true
        ) == ShareImageRenderer.maxNameLines)
    }

    /// 背景の色は写真から取る。写真が無くても文字が読める明るさにする。
    @Test(arguments: [true, false])
    func 背景は明るい色になる(hasPhoto: Bool) throws {
        let data = try ShareImageRenderer().render(ShareImageRenderer.Content(
            dishName: "唐揚げ", headline: "はじめて作りました", subline: nil,
            photo: hasPhoto ? try redPhoto() : nil
        ))
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        // 中央には写真があるので、背景だけの角を見る。
        let corner = try #require(image.cropping(to: CGRect(x: 4, y: 4, width: 1, height: 1)))
        let context = try bitmap(width: 1, height: 1)
        context.draw(corner, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let pixel = try #require(context.data).assumingMemoryBound(to: UInt8.self)

        #expect(Int(pixel[0]) + Int(pixel[1]) + Int(pixel[2]) > 450)
        #expect((pixel[0] > pixel[2] + 40) == hasPhoto)
    }

    /// 丸く切ると、上の端に近い行では写真の幅が 6 割ほどしか残らない。
    @Test func 写真を角丸の正方形で描く() throws {
        let data = try ShareImageRenderer().render(try content(name: "唐揚げ"))
        let widths = try photoWidths(in: data)
        let side = try #require(widths.max())

        #expect(widths.count == side)
        #expect(widths[side / 10] > side * 95 / 100)
        #expect(widths[0] < side)
    }

    @Test func 普通の長さの文字は変えない() throws {
        let original = try content(name: "鶏の唐揚げ", subline: "★★★★  片栗粉多め")

        let fitted = ShareImageRenderer.fitted(original)

        #expect(fitted.dishName == original.dishName)
        #expect(fitted.subline == original.subline)
    }
}
