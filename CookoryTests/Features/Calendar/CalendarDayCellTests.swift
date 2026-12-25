import SwiftUI
import Testing
@testable import Cookory

/// マスの幅は 7 等分で決まり、文字に合わせて広げられない。
@MainActor
struct CalendarDayCellTests {
    /// iPhone SE（第 3 世代）の 1 マスの幅。
    private static let narrowestCellWidth: CGFloat = 45

    private func render(_ size: DynamicTypeSize) throws -> Data {
        let renderer = ImageRenderer(
            content: CalendarDayCell(
                date: Date(timeIntervalSince1970: 1_798_675_200), summary: nil, isSelected: false
            )
            .frame(width: Self.narrowestCellWidth)
            .environment(\.locale, Locale(identifier: "ja_JP"))
            .dynamicTypeSize(size)
        )
        renderer.scale = 2
        return try #require(renderer.uiImage?.pngData())
    }

    /// AX1 では「31日」が収まる。それより大きくすると「…」だけになる。
    @Test(arguments: [DynamicTypeSize.accessibility3, .accessibility5])
    func 最大の文字サイズでも日付が省略されない(size: DynamicTypeSize) throws {
        #expect(try render(size) == render(.accessibility1))
    }

    @Test func 上限の文字サイズなら日付がマスの幅に収まる() {
        let font = UIFont.preferredFont(
            forTextStyle: .caption2,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .accessibilityMedium)
        )

        #expect(CalendarDayCell.largestTypeSize == .accessibility1)
        #expect(("31日" as NSString).size(withAttributes: [.font: font]).width <= Self.narrowestCellWidth)
    }

    @Test func 普通の範囲では文字サイズに追従する() throws {
        #expect(try render(.large) != render(.accessibility1))
    }
}
