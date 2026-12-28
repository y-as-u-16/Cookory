import CoreGraphics

/// 写真の拡大のしかた。`photo` は等倍で画面に収めた写真の大きさ、`container` は画面の大きさ。
nonisolated struct PhotoZoom: Equatable {
    static let maximumScale: CGFloat = 5
    static let doubleTapScale: CGFloat = 2.5

    private(set) var scale: CGFloat = 1
    private(set) var offset: CGSize = .zero

    /// - Parameter point: 指の位置。画面の中央を原点にする。
    func magnified(
        by factor: CGFloat, around point: CGPoint, photo: CGSize, in container: CGSize
    ) -> PhotoZoom {
        guard factor.isFinite, factor > 0 else { return self }
        let newScale = min(max(scale * factor, 1), Self.maximumScale)
        let ratio = newScale / scale
        let newOffset = CGSize(
            width: point.x - (point.x - offset.width) * ratio,
            height: point.y - (point.y - offset.height) * ratio
        )
        return Self.fitted(scale: newScale, offset: newOffset, photo: photo, in: container)
    }

    func moved(by translation: CGSize, photo: CGSize, in container: CGSize) -> PhotoZoom {
        let newOffset = CGSize(
            width: offset.width + translation.width, height: offset.height + translation.height
        )
        return Self.fitted(scale: scale, offset: newOffset, photo: photo, in: container)
    }

    func toggled(around point: CGPoint, photo: CGSize, in container: CGSize) -> PhotoZoom {
        guard scale == 1 else { return PhotoZoom() }
        return magnified(by: Self.doubleTapScale, around: point, photo: photo, in: container)
    }

    /// 写真の端が画面の内側へ入り、黒い余白が広がるのを防ぐ。
    private static func fitted(
        scale: CGFloat, offset: CGSize, photo: CGSize, in container: CGSize
    ) -> PhotoZoom {
        let limitX = max(0, (photo.width * scale - container.width) / 2)
        let limitY = max(0, (photo.height * scale - container.height) / 2)
        return PhotoZoom(
            scale: scale,
            offset: CGSize(
                width: min(max(offset.width, -limitX), limitX),
                height: min(max(offset.height, -limitY), limitY)
            )
        )
    }
}
