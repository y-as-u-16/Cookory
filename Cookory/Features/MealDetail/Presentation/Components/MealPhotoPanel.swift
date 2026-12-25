import SwiftUI

/// 写真を大きな丸い皿で見せる面。複数あるときは下の小さな丸で切り替える。
struct MealPhotoPanel: View {
    let photoIDs: [UUID]

    @State private var selectedID: UUID?

    private static let plateSize: CGFloat = 250
    private static let thumbnailSize: CGFloat = 52

    var body: some View {
        // 面の色は最初の写真で決める。切り替えるたびに変わると落ち着かない。
        CardPhotoReader(photoID: photoIDs.first) { _, tint in
            VStack(spacing: 14) {
                plate
                if photoIDs.count > 1 { thumbnails }
            }
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity)
            .background(
                tint, in: RoundedRectangle(cornerRadius: CornerRadius.panel, style: .continuous)
            )
        }
    }

    private var shownID: UUID? {
        selectedID.flatMap { photoIDs.contains($0) ? $0 : nil } ?? photoIDs.first
    }

    private var plate: some View {
        PhotoImageView(photoID: shownID, size: .hero)
            .frame(width: Self.plateSize, height: Self.plateSize)
            .clipShape(Circle())
            .accessibilityElement()
            .accessibilityLabel(
                Text(L10n.a11yPhotoIndex(
                    (shownID.flatMap(photoIDs.firstIndex) ?? 0) + 1, max(photoIDs.count, 1)
                ))
            )
            .accessibilityAddTraits(.isImage)
    }

    private var thumbnails: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Array(photoIDs.enumerated()), id: \.element) { index, photoID in
                    Button { selectedID = photoID } label: {
                        PhotoImageView(photoID: photoID)
                            .frame(width: Self.thumbnailSize, height: Self.thumbnailSize)
                            .clipShape(Circle())
                            .overlay {
                                Circle().strokeBorder(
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
