import SwiftUI

struct CalendarDayCell: View {
    let date: Date
    let summary: CalendarDaySummary?
    let isSelected: Bool

    /// マスの幅は画面の 7 等分で決まり、これより大きい文字は「…」に省略される。
    static let largestTypeSize = DynamicTypeSize.accessibility1

    static let height: CGFloat = 68

    /// iPhone SE のマスの幅（45pt）に収まる大きさ。
    private static let photoSize: CGFloat = 42

    var body: some View {
        VStack(spacing: 2) {
            Text(date, format: .dateTime.day())
                .appFont(.caption2)
                .foregroundStyle(summary == nil ? .secondary : .primary)
            // 記録の無い日には何も置かない。目印を出すと、記録が少ないうちは
            // ほぼ全日に付いて「何かある日」に見えてしまう。
            if let summary {
                PhotoThumbnailView(photoID: summary.thumbnailID, size: Self.photoSize)
                    .overlay(alignment: .topTrailing) {
                        // 2 件以上ある日だけ件数を出す。1 件のときは写真だけで足りる。
                        if summary.mealCount > 1 {
                            Text("\(summary.mealCount)")
                                .appFont(.caption2, weight: .bold)
                                .padding(3)
                                .background(.thinMaterial, in: Circle())
                        }
                    }
            }
        }
        .padding(.top, 4)
        .frame(height: Self.height, alignment: .top)
        .frame(maxWidth: .infinity)
        // 記録の無い日は数字しか無く、そのままだと数字の上しか押せない。
        .contentShape(Rectangle())
        .background(isSelected ? Color.accentColor.opacity(0.15) : .clear,
                    in: RoundedRectangle(cornerRadius: CornerRadius.thumbnail))
        // 薄い塗りだけでは Increase Contrast でも埋もれる。枠で形も変える。
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: CornerRadius.thumbnail)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .dynamicTypeSize(...Self.largestTypeSize)
    }
}
