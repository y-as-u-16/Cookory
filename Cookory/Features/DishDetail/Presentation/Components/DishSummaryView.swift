import SwiftUI

struct DishSummaryView: View {
    let history: DishHistory

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PhotoImageView(photoID: history.latestPhotoID, size: .hero)
                .frame(height: 220)
                .clipShape(RoundedRectangle(cornerRadius: CornerRadius.hero, style: .continuous))
                .frame(maxWidth: .infinity)
            Text(L10n.dishCookCount(history.cookCount))
                .appFont(.title3, weight: .semibold)
                .accessibilityIdentifier("dishCookCount")
            if let lastCookedAt = history.lastCookedAt {
                Text(L10n.dishLastCooked(lastCookedAt))
                    .appFont(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
