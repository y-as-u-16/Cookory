import UIKit

/// カードに出す写真と、そこから決めた色。
nonisolated struct CardPhoto: Sendable {
    let image: UIImage
    let tint: CardTint

    /// サムネイルを読み、画面の外で展開してから返す。
    ///
    /// 展開を描画まで遅らせると、スクロール中にメインスレッドが止まる。
    static func load(id: UUID, from storage: any ImageStorage) async -> CardPhoto? {
        if let cached = CardPhotoCache.shared.photo(for: id) { return cached }
        guard let data = try? await storage.loadThumbnail(id: id),
              let decoded = await UIImage(data: data)?.byPreparingForDisplay(),
              let cgImage = decoded.cgImage else { return nil }
        let photo = CardPhoto(image: decoded, tint: CardTint(image: cgImage))
        CardPhotoCache.shared.store(photo, for: id)
        return photo
    }
}

/// `PhotoImageCache` と同じ理由で無効化は持たない。
private nonisolated final class CardPhotoCache: @unchecked Sendable {
    static let shared = CardPhotoCache()

    private final class Entry {
        let photo: CardPhoto
        init(_ photo: CardPhoto) { self.photo = photo }
    }

    private let storage = NSCache<NSUUID, Entry>()

    private init() {
        storage.totalCostLimit = 64 * 1024 * 1024
    }

    func photo(for id: UUID) -> CardPhoto? {
        storage.object(forKey: id as NSUUID)?.photo
    }

    func store(_ photo: CardPhoto, for id: UUID) {
        let pixels = photo.image.size.width * photo.image.size.height
            * photo.image.scale * photo.image.scale
        storage.setObject(Entry(photo), forKey: id as NSUUID, cost: Int(pixels) * 4)
    }
}
