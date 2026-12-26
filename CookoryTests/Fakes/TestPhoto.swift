import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
@testable import Cookory

/// 撮影日や位置情報を埋め込んだ JPEG を作る。
enum TestPhoto {
    static func jpeg(takenAt text: String? = nil, offset: String? = nil, hasLocation: Bool = false) -> Data {
        let context = CGContext(
            data: nil, width: 40, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(red: 0.8, green: 0.4, blue: 0.2, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))

        var exif: [CFString: Any] = [:]
        exif[kCGImagePropertyExifDateTimeOriginal] = text
        exif[kCGImagePropertyExifOffsetTimeOriginal] = offset
        var properties: [CFString: Any] = [kCGImagePropertyExifDictionary: exif]
        if hasLocation {
            properties[kCGImagePropertyGPSDictionary] = [
                kCGImagePropertyGPSLatitude: 35.0, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 139.0, kCGImagePropertyGPSLongitudeRef: "E",
            ]
        }
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(
            data, UTType.jpeg.identifier as CFString, 1, nil
        )!
        CGImageDestinationAddImage(destination, context.makeImage()!, properties as CFDictionary)
        CGImageDestinationFinalize(destination)
        return data as Data
    }
}

/// 写真ライブラリで選んだ写真の代わり。
@MainActor
final class StubPickedPhoto: PickedPhoto {
    nonisolated let libraryID: String?
    var data: Data?
    var gate: AsyncGate?
    private(set) var isWaiting = false
    private(set) var loadCount = 0

    init(_ libraryID: String? = nil, data: Data?) {
        self.libraryID = libraryID
        self.data = data
    }

    func loadData() async throws -> Data? {
        loadCount += 1
        if let gate {
            isWaiting = true
            await gate.wait()
            isWaiting = false
        }
        return data
    }
}
