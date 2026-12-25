import SwiftUI

/// 一覧に並べる横長のカード。丸い写真の色を面に使う。
struct DishRowCard<Content: View>: View {
    let photoID: UUID?
    @ViewBuilder let content: Content

    @ScaledMetric(relativeTo: .body) private var plateSize: CGFloat = 64
    private static var largestPlate: CGFloat { 96 }

    var body: some View {
        CardPhotoReader(photoID: photoID) { photo, tint in
            HStack(spacing: 14) {
                DishPlate(image: photo?.image, size: min(plateSize, Self.largestPlate))
                content.frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(AppColor.cardInk)
            .padding(EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 16))
            .background(
                tint, in: RoundedRectangle(cornerRadius: CornerRadius.dishCard, style: .continuous)
            )
            // 写真と文字の隙間が反応しないと、狙って突く操作になる。
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// List の行に置くとき、カードどうしの間だけを空ける。
    func cardListRow() -> some View {
        listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
    }
}
