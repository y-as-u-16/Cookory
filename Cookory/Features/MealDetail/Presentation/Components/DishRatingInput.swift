import SwiftUI

/// 星を押して評価を付ける。付けた星をもう一度押すと外れる。
struct DishRatingInput: View {
    @Binding var rating: DishRating?

    private static let minimumTarget: CGFloat = 44

    var body: some View {
        HStack(spacing: 0) {
            ForEach(DishRating.range, id: \.self) { value in
                Button {
                    rating = rating?.value == value ? nil : DishRating(value)
                } label: {
                    Image(systemName: value <= (rating?.value ?? 0) ? "star.fill" : "star")
                        .font(.title2)
                        .foregroundStyle(Color.accentColor)
                        .frame(minWidth: Self.minimumTarget, minHeight: Self.minimumTarget)
                        .contentShape(Rectangle())
                }
                // 既定のスタイルは行全体を押せる範囲にしてしまう。
                .buttonStyle(.borderless)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        // 5 つのボタンとして読むと、1 品ごとに 5 回スワイプが要る。
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L10n.a11yRating))
        .accessibilityValue(Text(rating.map { L10n.dishRatingValue($0.value) } ?? L10n.a11yRatingNone))
        .accessibilityAdjustableAction { direction in
            let current = rating?.value ?? 0
            switch direction {
            case .increment: rating = DishRating(current + 1) ?? rating
            case .decrement: rating = DishRating(current - 1)
            @unknown default: break
            }
        }
    }
}
