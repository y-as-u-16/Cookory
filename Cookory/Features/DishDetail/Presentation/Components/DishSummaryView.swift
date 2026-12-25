import SwiftUI

/// 料理の顔。番号・名前と、いちばん新しい写真。
struct DishSummaryView: View {
    let history: DishHistory

    private static let plateSize: CGFloat = 170

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        CardPhotoReader(photoID: history.latestPhotoID) { photo, tint in
            layout {
                VStack(alignment: .leading, spacing: 4) {
                    if let number = history.number {
                        Text(verbatim: "No.\(number)").appFont(.headline, weight: .heavy)
                    }
                    Text(history.dish.name.value).appFont(.title2, weight: .bold)
                    if let lastCookedAt = history.lastCookedAt {
                        Text(L10n.dishLastCooked(lastCookedAt)).appFont(.footnote)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                DishPlate(image: photo?.image, size: Self.plateSize)
            }
            .foregroundStyle(AppColor.cardInk)
            .padding(18)
            .frame(maxWidth: .infinity)
            .background(
                tint, in: RoundedRectangle(cornerRadius: CornerRadius.panel, style: .continuous)
            )
        }
        .accessibilityElement(children: .combine)
    }

    private var layout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: 12))
    }
}
