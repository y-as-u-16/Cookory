import SwiftUI

/// 写真を読み、写真から決めたカードの色と一緒に渡す。
struct CardPhotoReader<Content: View>: View {
    let photoID: UUID?
    @ViewBuilder let content: (CardPhoto?, Color) -> Content

    @Environment(\.dependencies) private var dependencies
    @Environment(\.colorScheme) private var colorScheme
    @State private var photo: CardPhoto?
    /// 写真が差し替わったとき、前の写真が後から届いて上書きするのを防ぐ。
    @State private var requestedID: UUID?

    var body: some View {
        content(photo, Color((photo?.tint ?? .neutral).rgb(isDark: colorScheme == .dark)))
            .task(id: photoID) { await load() }
    }

    private func load() async {
        requestedID = photoID
        guard let photoID, let storage = dependencies?.imageStorage else {
            photo = nil
            return
        }
        let loaded = await CardPhoto.load(id: photoID, from: storage)
        guard requestedID == photoID else { return }
        photo = loaded
    }
}

/// 角丸の正方形に切った写真。写真がなければ食器の印を出す。
struct DishPhoto: View {
    let image: UIImage?
    let size: CGFloat
    var emptyFill = AnyShapeStyle(.white.opacity(0.45))

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                PhotoShape().fill(emptyFill)
                    .overlay {
                        Image(systemName: "fork.knife")
                            .font(.system(size: size * 0.22))
                            .opacity(0.45)
                    }
            }
        }
        .frame(width: size, height: size)
        .clipShape(PhotoShape())
        .accessibilityHidden(true)
    }
}

/// 名前と一言を添えた、写真の色のカード。
struct DishCard: View {
    let title: String
    let subtitle: Text
    let photoID: UUID?

    static let width: CGFloat = 160
    private static let photoSize: CGFloat = 96

    var body: some View {
        CardPhotoReader(photoID: photoID) { photo, tint in
            VStack(alignment: .leading, spacing: 2) {
                // 名前をまだ付けていない記録で、空の行が残るのを防ぐ。
                if !title.isEmpty {
                    Text(title)
                        .appFont(.headline)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                subtitle.appFont(.footnote)
                Spacer(minLength: 8)
                DishPhoto(image: photo?.image, size: Self.photoSize)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .foregroundStyle(AppColor.cardInk)
            .padding(EdgeInsets(top: 12, leading: 14, bottom: 10, trailing: 10))
            .frame(width: Self.width)
            .frame(minHeight: 176, maxHeight: .infinity)
            .background(
                tint, in: RoundedRectangle(cornerRadius: CornerRadius.dishCard, style: .continuous)
            )
        }
        .accessibilityElement(children: .combine)
    }
}
