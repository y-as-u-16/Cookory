import SwiftUI

/// 写真を撮ったままの形で見せる面。複数あるときは下の小さな写真で切り替える。
struct MealPhotoPanel: View {
    let photoIDs: [UUID]

    @State private var selectedID: UUID?
    @State private var zoomed: ZoomedPhoto?

    private static let maxStageSide: CGFloat = 340
    private static let thumbnailSize: CGFloat = 52
    private static let minimumTapSide: CGFloat = 44

    var body: some View {
        // 面の色は最初の写真で決める。切り替えるたびに変わると落ち着かない。
        CardPhotoReader(photoID: photoIDs.first) { _, tint in
            VStack(spacing: 14) {
                stage
                if photoIDs.count > 1 { thumbnails }
            }
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity)
            .background(
                tint, in: RoundedRectangle(cornerRadius: CornerRadius.panel, style: .continuous)
            )
        }
        .fullScreenCover(item: $zoomed) { photo in
            PhotoViewer(photo: photo) { zoomed = nil }
        }
    }

    private var shownID: UUID? {
        selectedID.flatMap { photoIDs.contains($0) ? $0 : nil } ?? photoIDs.first
    }

    private var shownLabel: LocalizedStringResource {
        L10n.a11yPhotoIndex(
            (shownID.flatMap(photoIDs.firstIndex) ?? 0) + 1, max(photoIDs.count, 1)
        )
    }

    /// 写真の形に合わせて高さを変えると、読み込みや切り替えのたびに下の入力欄が動く。
    private var stage: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { photo }
            .frame(maxWidth: Self.maxStageSide)
            .padding(.horizontal, 18)
    }

    @ViewBuilder
    private var photo: some View {
        if let shownID {
            Button { zoomed = ZoomedPhoto(id: shownID, label: shownLabel) } label: {
                shownPhoto
                    // 極端に細長い写真でも押せる幅を残す。
                    .frame(minWidth: Self.minimumTapSide, minHeight: Self.minimumTapSide)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(shownLabel))
            .accessibilityHint(Text(L10n.a11yZoomPhoto))
            .accessibilityAddTraits(.isImage)
            .accessibilityIdentifier("mealPhoto")
        } else {
            shownPhoto
                .accessibilityElement()
                .accessibilityLabel(Text(shownLabel))
                .accessibilityAddTraits(.isImage)
        }
    }

    private var shownPhoto: some View {
        PhotoImageView(photoID: shownID, size: .hero, contentMode: .fit).clipShape(PhotoShape())
    }

    private var thumbnails: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Array(photoIDs.enumerated()), id: \.element) { index, photoID in
                    Button { selectedID = photoID } label: {
                        PhotoImageView(photoID: photoID)
                            .frame(width: Self.thumbnailSize, height: Self.thumbnailSize)
                            .clipShape(PhotoShape())
                            .overlay {
                                PhotoShape().strokeBorder(
                                    photoID == shownID ? AppColor.cardInk : .white, lineWidth: 3
                                )
                            }
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(Text(L10n.a11yPhotoIndex(index + 1, photoIDs.count)))
                    .accessibilityHint(Text(L10n.a11yShowPhoto))
                    .accessibilityAddTraits(photoID == shownID ? .isSelected : [])
                }
            }
            .padding(.horizontal, 18)
        }
        // 少ないときは中央に寄せる。
        .defaultScrollAnchor(.center, for: .alignment)
    }
}
