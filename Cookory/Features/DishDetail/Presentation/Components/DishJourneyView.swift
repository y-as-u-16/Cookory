import SwiftUI

/// 1 回目から今までの道のり。新しい回ほど皿を大きくして、上達を見せる。
struct DishJourneyView: View {
    let entries: [DishHistoryEntry]

    nonisolated static let smallestPlate: CGFloat = 68
    nonisolated static let largestPlate: CGFloat = 104

    var body: some View {
        // 数十回作った料理でも、見えている分の写真だけを読む。
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                DishJourneyRow(
                    entry: entry,
                    ordinal: entries.count - index,
                    plateSize: Self.plateSize(ordinal: entries.count - index, total: entries.count),
                    isNewest: index == 0,
                    isOldest: index == entries.count - 1
                )
            }
        }
    }

    nonisolated static func plateSize(ordinal: Int, total: Int) -> CGFloat {
        guard total > 1 else { return largestPlate }
        let progress = CGFloat(ordinal - 1) / CGFloat(total - 1)
        return smallestPlate + (largestPlate - smallestPlate) * progress
    }
}

private struct DishJourneyRow: View {
    let entry: DishHistoryEntry
    let ordinal: Int
    let plateSize: CGFloat
    let isNewest: Bool
    let isOldest: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            rail
            layout {
                CardPhotoReader(photoID: entry.photoID) { photo, _ in
                    DishPlate(
                        image: photo?.image, size: plateSize, emptyFill: AnyShapeStyle(.quaternary)
                    )
                }
                .frame(width: DishJourneyView.largestPlate)
                details
            }
            .padding(.vertical, 8)
        }
        .accessibilityElement(children: .combine)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.cookOrdinal(ordinal)).appFont(.headline, weight: .bold)
            Text(entry.log.cookedAt, format: Date.FormatStyle(date: .numeric, time: .omitted))
                .appFont(.footnote)
                .foregroundStyle(.secondary)
            if let rating = entry.log.rating {
                RatingView(rating: rating)
            }
            if let note = entry.log.note {
                Text(note).appFont(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var layout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 14))
    }

    /// 端の回では、点から先の線を描かない。
    private var rail: some View {
        VStack(spacing: 0) {
            Rectangle().fill(isNewest ? .clear : AppColor.highlight)
            Rectangle().fill(isOldest ? .clear : AppColor.highlight)
        }
        .frame(width: 4)
        .overlay {
            Circle().fill(Color.accentColor).frame(width: 12, height: 12)
        }
        .frame(width: 12)
    }
}

/// 星の表示。DishRating.range を単一の情報源にする。
struct RatingView: View {
    let rating: DishRating

    var body: some View {
        HStack(spacing: 2) {
            ForEach(DishRating.range, id: \.self) { value in
                Image(systemName: value <= rating.value ? "star.fill" : "star")
                    .appFont(.caption1)
                    .foregroundStyle(Color.accentColor)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(L10n.dishRatingValue(rating.value)))
    }
}
