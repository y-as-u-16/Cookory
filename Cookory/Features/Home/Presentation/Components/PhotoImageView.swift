import SwiftUI

/// 写真の表示。用途に応じた解像度で読む。
///
/// すべてをサムネイル（400px）で読むと大きく出す場所で粗くなり、
/// すべてを原本（2048px）で読むと小さな一覧でデコードが重い。
struct PhotoImageView: View {
    enum Size {
        /// 一覧の小さなサムネイル。
        case thumbnail
        /// 画面幅いっぱいに近い大きさ。
        case hero
        /// 全画面で広げて見る大きさ。保存している写真の長辺と同じ。
        case full

        /// 読み出す長辺の画素数。Retina を考慮して表示 pt の 3 倍を目安にする。
        var maxDimension: Int {
            switch self {
            case .thumbnail: 400
            case .hero: 1200
            case .full: 2048
            }
        }
    }

    let photoID: UUID?
    var size: Size = .thumbnail
    var contentMode: ContentMode = .fill

    @Environment(\.dependencies) private var dependencies
    @State private var image: UIImage?
    /// 切り替えが続いたとき、先に頼んだ写真が後から届いて上書きするのを防ぐ。
    @State private var requestedID: UUID?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: contentMode)
            } else {
                Rectangle()
                    .fill(.quaternary)
                    .overlay(Image(systemName: "photo").foregroundStyle(.secondary))
            }
        }
        .clipped()
        // onDisappear で解放すると、photoID が変わらない限り task が再実行されず、
        // 画面に戻ってもプレースホルダのまま残る。解放は View の破棄に任せる。
        .task(id: photoID) { await load() }
    }

    private func load() async {
        requestedID = photoID
        guard let photoID, let storage = dependencies?.imageStorage else {
            image = nil
            return
        }

        if let cached = PhotoImageCache.shared.image(for: photoID, maxDimension: size.maxDimension) {
            image = cached
            return
        }

        let data: Data?
        switch size {
        case .thumbnail:
            data = try? await storage.loadThumbnail(id: photoID)
        case .hero:
            data = try? await storage.loadDisplayImage(
                id: photoID, maxDimension: size.maxDimension
            )
        case .full:
            // 作り直すと、スクリーンショットの文字が圧縮で荒れる。
            data = try? await storage.load(id: photoID)
        }

        // 失敗時は nil に戻す。前の写真が残ると別の記録の画像を見せてしまう。
        let loaded = data.flatMap { UIImage(data: $0) }
        if let loaded {
            PhotoImageCache.shared.store(loaded, for: photoID, maxDimension: size.maxDimension)
        }
        guard requestedID == photoID else { return }
        image = loaded
    }
}
