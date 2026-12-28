import SwiftUI

/// 前に付けた料理名の候補。押すとその料理として追加する。
struct DishSuggestionStrip: View {
    let suggestions: [CookbookItem]
    let onSelect: (CookbookItem) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(suggestions) { suggestion in
                    Button { onSelect(suggestion) } label: { DishSuggestionChip(item: suggestion) }
                        // 既定のスタイルは行全体を押せる範囲にしてしまう。
                        .buttonStyle(.borderless)
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

private struct DishSuggestionChip: View {
    let item: CookbookItem

    @ScaledMetric(relativeTo: .subheadline) private var photoSize: CGFloat = 32
    private static let largestPhoto: CGFloat = 52
    /// 長い名前 1 つで欄が埋まり、次の候補があると分からなくなるのを防ぐ。
    @ScaledMetric(relativeTo: .subheadline) private var maxNameWidth: CGFloat = 200
    private static let largestNameWidth: CGFloat = 280
    private let shape = RoundedRectangle(cornerRadius: CornerRadius.card, style: .continuous)

    var body: some View {
        CardPhotoReader(photoID: item.latestPhotoID) { photo, tint in
            HStack(spacing: 8) {
                DishPhoto(image: photo?.image, size: min(photoSize, Self.largestPhoto))
                Text(item.dish.name.value)
                    .appFont(.subheadline)
                    .lineLimit(1)
                    .frame(maxWidth: min(maxNameWidth, Self.largestNameWidth), alignment: .leading)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(AppColor.cardInk)
            .padding(EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 14))
            .background(tint, in: shape)
            .contentShape(shape)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(item.dish.name.value))
        .accessibilityHint(Text(L10n.a11ySuggestionHint))
    }
}
