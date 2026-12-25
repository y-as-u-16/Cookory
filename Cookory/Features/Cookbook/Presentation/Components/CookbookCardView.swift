import SwiftUI

/// 図鑑の 1 枚。番号・料理名・回数の点・写真を載せる。
struct CookbookCardView: View {
    let item: CookbookItem

    @Environment(\.dependencies) private var dependencies
    @Environment(\.colorScheme) private var colorScheme
    @State private var photo: CardPhoto?

    private static let photoSize: CGFloat = 104

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(verbatim: "No.\(item.number)").appFont(.subheadline, weight: .heavy)
                Spacer()
                if item.dish.isFavorite {
                    Image(systemName: "heart.fill").appFont(.footnote)
                }
            }
            Text(item.dish.name.value)
                .appFont(.headline)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 6)
            HStack(alignment: .bottom, spacing: 0) {
                if hasRecord {
                    CookCountDots(count: item.cookCount).padding(.bottom, 4)
                } else {
                    Text(L10n.cookbookNoRecord).appFont(.footnote).padding(.bottom, 4)
                }
                Spacer(minLength: 0)
                plate
            }
        }
        .foregroundStyle(hasRecord ? AnyShapeStyle(AppColor.cardInk) : AnyShapeStyle(.secondary))
        .padding(EdgeInsets(top: 12, leading: 14, bottom: 10, trailing: 10))
        .frame(maxWidth: .infinity, minHeight: 184, maxHeight: .infinity)
        .background { cardBackground }
        .task(id: item.latestPhotoID) { await load() }
    }

    private var hasRecord: Bool { item.cookCount > 0 }

    /// 記録のない料理は枠だけにして、写真がないだけの料理と見分けられるようにする。
    @ViewBuilder
    private var cardBackground: some View {
        let shape = RoundedRectangle(cornerRadius: CornerRadius.dishCard, style: .continuous)
        if hasRecord {
            shape.fill(Color((photo?.tint ?? .neutral).rgb(isDark: colorScheme == .dark)))
        } else {
            shape.strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
        }
    }

    private var plate: some View {
        Group {
            if let photo {
                Image(uiImage: photo.image).resizable().scaledToFill()
            } else {
                Circle().fill(hasRecord ? AnyShapeStyle(.white.opacity(0.45)) : AnyShapeStyle(.quaternary))
                    .overlay(Image(systemName: "fork.knife").appFont(.title2).opacity(0.45))
            }
        }
        .frame(width: Self.photoSize, height: Self.photoSize)
        .clipShape(Circle())
    }

    private func load() async {
        guard let photoID = item.latestPhotoID, let storage = dependencies?.imageStorage else {
            photo = nil
            return
        }
        photo = await CardPhoto.load(id: photoID, from: storage)
    }
}
