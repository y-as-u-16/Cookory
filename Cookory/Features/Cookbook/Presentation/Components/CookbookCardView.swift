import SwiftUI

/// 図鑑の 1 枚。色は料理の写真から決める。
struct CookbookCardView: View {
    let item: CookbookItem

    private static let photoSize: CGFloat = 104

    var body: some View {
        CardPhotoReader(photoID: item.latestPhotoID) { photo, tint in
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(verbatim: "No.\(item.number)").appFont(.subheadline, weight: .heavy)
                    Spacer()
                    if item.dish.isFavorite {
                        Image(systemName: "heart.fill")
                            .appFont(.footnote)
                            .accessibilityLabel(Text(L10n.sortFavorite))
                    }
                }
                Text(item.dish.name.value)
                    .appFont(.headline)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                // 写真の横に置くと、小さい端末で途中で折れる。
                if !hasRecord { Text(L10n.cookbookNoRecord).appFont(.footnote) }
                Spacer(minLength: 6)
                HStack(alignment: .bottom, spacing: 0) {
                    if hasRecord {
                        CookCountDots(count: item.cookCount).padding(.bottom, 4)
                    }
                    Spacer(minLength: 0)
                    DishPhoto(
                        image: photo?.image,
                        size: Self.photoSize,
                        emptyFill: hasRecord
                            ? AnyShapeStyle(.white.opacity(0.45)) : AnyShapeStyle(.quaternary)
                    )
                }
            }
            .foregroundStyle(hasRecord ? AnyShapeStyle(AppColor.cardInk) : AnyShapeStyle(.secondary))
            .padding(EdgeInsets(top: 12, leading: 14, bottom: 10, trailing: 10))
            .frame(maxWidth: .infinity, minHeight: 184, maxHeight: .infinity)
            .background { background(tint) }
        }
        // 点線のカードは塗りが無く、余白を押しても反応しない。
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var hasRecord: Bool { item.cookCount > 0 }

    /// 記録のない料理は枠だけにして、写真がないだけの料理と見分けられるようにする。
    @ViewBuilder
    private func background(_ tint: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: CornerRadius.dishCard, style: .continuous)
        if hasRecord {
            shape.fill(tint)
        } else {
            shape.strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
        }
    }
}
