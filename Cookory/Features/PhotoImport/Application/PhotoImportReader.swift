import CoreGraphics
import Foundation
import ImageIO

/// 確認の画面に要るものだけを写真から取り出す。
nonisolated enum PhotoImportReader {
    private static let thumbnailDimension = 240

    /// 画面を止めないよう、画面の外で読む。
    /// - Returns: 画像として開けなければ nil。
    static func read(
        _ data: Data, now: Date, timeZone: TimeZone
    ) async -> (thumbnail: CGImage, capturedAt: Date?)? {
        await Task.detached {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                      kCGImageSourceCreateThumbnailFromImageAlways: true,
                      kCGImageSourceCreateThumbnailWithTransform: true,
                      kCGImageSourceThumbnailMaxPixelSize: thumbnailDimension,
                  ] as CFDictionary) else { return nil }
            return (
                thumbnail,
                PhotoCaptureDateReader.captureDate(in: data, now: now, timeZone: timeZone)
            )
        }.value
    }
}
