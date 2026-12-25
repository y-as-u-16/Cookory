import Foundation
import ImageIO
import Observation
import UIKit

/// 一覧のサムネイルの一辺。Retina 3x の 56pt 枠に足りる大きさ。
private nonisolated let thumbnailPixelSize = 200

/// 撮った写真と、撮影の処理中かどうか。
///
/// カメラが無くてもテストできるよう、AVFoundation から切り離す。
@MainActor
@Observable
final class CameraShots {
    /// 撮影した 1 枚。
    ///
    /// サムネイルを撮影時に 1 度だけ作って持つ。表示のたびにフル解像度の
    /// JPEG を展開すると、10 枚溜まった時点でメモリを圧迫する。
    struct Shot: Identifiable {
        let id = UUID()
        let data: Data
        let thumbnail: UIImage
    }

    /// 撮影済みの写真。撮った順に並ぶ。
    private(set) var captured: [Shot] = []

    private(set) var isCapturing = false

    /// 撮れる枚数の上限。写真ライブラリ選択と揃える。
    let limit: Int

    init(limit: Int) {
        self.limit = limit
    }

    var hasCaptured: Bool { !captured.isEmpty }

    var canCapture: Bool { !isCapturing && captured.count < limit }

    /// 処理中の 1 枚は captured に無い。確定する前に閉じると、気づかれずに消える。
    var canFinish: Bool { hasCaptured && !isCapturing }

    /// 撮った後に写真選びへ移ると、撮った写真が消えてしまう。
    var canChooseFromLibrary: Bool { !hasCaptured && !isCapturing }

    /// 1 枚撮って加える。撮れなければ何も加えない。
    func capture(_ takePhoto: () async -> Data?) async {
        guard canCapture else { return }
        isCapturing = true
        defer { isCapturing = false }

        guard let data = await takePhoto(),
              let thumbnail = await Self.makeThumbnail(from: data) else { return }
        captured.append(Shot(data: data, thumbnail: thumbnail))
    }

    /// 直前の 1 枚を取り消す。撮り直しのたびに画面を出入りさせないため。
    func undoLast() {
        guard !captured.isEmpty else { return }
        captured.removeLast()
    }

    /// 撮影直後の 1 枚を一覧用に縮める。デコードは重いのでメインスレッドから外す。
    private static func makeThumbnail(from data: Data) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: thumbnailPixelSize,
            ]
            guard let image = CGImageSourceCreateThumbnailAtIndex(
                source, 0, options as CFDictionary
            ) else { return nil }
            return UIImage(cgImage: image)
        }.value
    }
}
