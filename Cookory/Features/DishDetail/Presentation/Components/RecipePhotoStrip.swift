import PhotosUI
import SwiftUI

/// レシピに貼ったスクリーンショット。
///
/// Web やアプリで見つけたレシピを文字に起こし直さず残せるようにする。
/// リンクだけだと、リンク先が消えたときに手元に何も残らない。
struct RecipePhotoStrip: View {
    /// 一度に貼れる枚数の上限。記録の写真と揃える。
    static let limit = 10

    let photoIDs: [UUID]
    let onAdd: ([Data]) -> Void
    let onRemove: (UUID) -> Void

    @State private var selection: [PhotosPickerItem] = []
    @State private var zoomed: ZoomedPhoto?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(photoIDs.enumerated()), id: \.element) { index, photoID in
                    thumbnail(photoID, label: L10n.a11yPhotoIndex(index + 1, photoIDs.count))
                }
                addButton
            }
            .padding(.vertical, 4)
        }
        // task(id:) にすると画面の破棄で読み込みが自動で止まる。素の Task
        // だと戻ったあとも走り続け、消えた画面に写真を渡してしまう。
        .task(id: selection) {
            guard !selection.isEmpty else { return }
            await load(selection)
        }
        .fullScreenCover(item: $zoomed) { target in
            PhotoViewer(photo: target) { zoomed = nil }
        }
    }

    private func thumbnail(_ photoID: UUID, label: LocalizedStringResource) -> some View {
        Button {
            zoomed = ZoomedPhoto(id: photoID, label: label)
        } label: {
            PhotoImageView(photoID: photoID, size: .thumbnail)
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: CornerRadius.thumbnail, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
        .accessibilityHint(Text(L10n.a11yZoomPhoto))
        .overlay(alignment: .topTrailing) {
            Button {
                onRemove(photoID)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .black.opacity(0.55))
                    // 既定のままだと 17pt 程度。隣のサムネイルと 8pt しか
                    // 離れておらず、誤タップで写真が消える。
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .offset(x: 5, y: -5)
            .accessibilityLabel(Text(L10n.recipePhotoRemove))
        }
    }

    private var addButton: some View {
        PhotosPicker(
            selection: $selection,
            maxSelectionCount: Self.limit,
            matching: .images,
            photoLibrary: .shared()
        ) {
            RoundedRectangle(cornerRadius: CornerRadius.thumbnail, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4]))
                .foregroundStyle(.tertiary)
                .frame(width: 72, height: 72)
                .overlay {
                    Image(systemName: "plus")
                        .appFont(.title3)
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L10n.recipePhotoAdd))
    }

    private func load(_ items: [PhotosPickerItem]) async {
        var images: [Data] = []
        for item in items {
            guard !Task.isCancelled else { return }
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            images.append(data)
        }
        guard !Task.isCancelled else { return }
        selection = []
        onAdd(images)
    }
}
