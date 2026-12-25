import SwiftUI

struct CookbookRowView: View {
    let item: CookbookItem

    var body: some View {
        DishRowCard(photoID: item.latestPhotoID) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(verbatim: "No.\(item.number)").appFont(.caption1, weight: .heavy)
                    if item.dish.isFavorite {
                        Image(systemName: "heart.fill")
                            .appFont(.caption2)
                            .accessibilityLabel(Text(L10n.sortFavorite))
                    }
                }
                Text(item.dish.name.value).appFont(.headline).lineLimit(2)
                HStack(spacing: 8) {
                    Text(item.cookCount > 0 ? L10n.cookCount(item.cookCount) : L10n.cookbookNoRecord)
                    if let lastCookedAt = item.lastCookedAt {
                        Text(lastCookedAt, format: .relative(presentation: .named))
                    }
                }
                .appFont(.footnote)
            }
        }
    }
}
