import SwiftUI

/// 最新の一皿を大きく見せるカード。
///
/// 料理名は写真に重ねない。写真の明るさは選べず、文字が読めなくなるため。
struct MealHeroCard: View {
    let recent: RecentMeal
    let latestDish: LatestDish?

    private static let maxPhotoSize: CGFloat = 230

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        CardPhotoReader(photoID: recent.meal.photoIDs.first) { _, tint in
            VStack(alignment: .leading, spacing: 4) {
                if typeSize.isAccessibilitySize {
                    photo.frame(maxWidth: .infinity)
                    caption
                } else {
                    HStack(alignment: .top, spacing: 8) {
                        // 狭い端末では写真の方を縮める。文字を縮めると単語の途中で折れる。
                        caption.fixedSize()
                        Spacer(minLength: 0)
                        photo
                    }
                }
                if let title = recent.title {
                    Text(title)
                        .appFont(.title1, weight: .bold)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                if let latestDish {
                    Text(L10n.cookOrdinal(latestDish.cookCount)).appFont(.headline)
                }
            }
            .foregroundStyle(AppColor.cardInk)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                tint, in: RoundedRectangle(cornerRadius: CornerRadius.panel, style: .continuous)
            )
        }
        .accessibilityElement(children: .combine)
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(recent.meal.occurredAt, format: .relative(presentation: .named))
                .appFont(.subheadline)
            if let latestDish {
                Text(verbatim: "No.\(latestDish.number)").appFont(.headline, weight: .heavy)
            }
        }
    }

    private var photo: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { PhotoImageView(photoID: recent.meal.photoIDs.first, size: .hero) }
            .clipShape(PhotoShape())
            .frame(maxWidth: Self.maxPhotoSize)
            .overlay(alignment: .bottomTrailing) {
                if recent.meal.photoIDs.count > 1 {
                    PhotoCountBadge(count: recent.meal.photoIDs.count).padding(8)
                }
            }
    }
}

/// 写真が複数あることを示す。1 枚のときは出さない。
struct PhotoCountBadge: View {
    let count: Int

    var body: some View {
        Label("\(count)", systemImage: "square.on.square")
            .appFont(.caption1, weight: .semibold)
            .foregroundStyle(AppColor.cardInk)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.white.opacity(0.85), in: Capsule())
            .accessibilityLabel(Text(L10n.photoCount(count)))
    }
}
