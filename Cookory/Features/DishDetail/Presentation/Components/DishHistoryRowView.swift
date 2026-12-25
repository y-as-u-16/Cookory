import SwiftUI

struct DishHistoryRowView: View {
    let entry: DishHistoryEntry

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            PhotoThumbnailView(photoID: entry.photoID)
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.log.cookedAt, format: Date.FormatStyle(date: .numeric, time: .omitted))
                    .appFont(.subheadline, weight: .medium)
                if let rating = entry.log.rating {
                    RatingView(rating: rating)
                }
                if let note = entry.log.note {
                    Text(note).appFont(.caption1).foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
    }
}

/// 星の表示。DishRating.range を単一の情報源にする。
struct RatingView: View {
    let rating: DishRating

    var body: some View {
        HStack(spacing: 2) {
            ForEach(DishRating.range, id: \.self) { value in
                Image(systemName: value <= rating.value ? "star.fill" : "star")
                    .appFont(.caption2)
                    .foregroundStyle(AppColor.star)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(L10n.dishRatingValue(rating.value)))
    }
}
