import CoreGraphics
import Foundation

/// 月のまとめを SNS 共有用の画像にする。
struct ShareMonthUseCase: Sendable {
    private let imageStorage: ImageStorage
    private let renderer: MonthShareImageRenderer

    init(
        imageStorage: ImageStorage,
        renderer: MonthShareImageRenderer = MonthShareImageRenderer()
    ) {
        self.imageStorage = imageStorage
        self.renderer = renderer
    }

    /// - Returns: 共有シートへ渡す PNG。
    func execute(summary: MonthlySummary, locale: Locale) async throws -> Data {
        let highlights = summary.highlights(limit: MonthShareImageRenderer.photoLimit)
        let detail = Int(MonthShareImageRenderer.plateSize(count: highlights.count) * 1.5)
        var photos: [Data] = []
        for highlight in highlights {
            // 読めない写真は飛ばす。残りの写真と言葉だけでも月のまとめになる。
            if let photo = try? await imageStorage.loadDisplayImage(
                id: highlight.photoID, maxDimension: detail
            ) {
                photos.append(photo)
            }
        }
        return try renderer.render(MonthShareImageRenderer.Content(
            month: summary.month.formatted(.dateTime.year().month(.wide).locale(locale)),
            headline: String(localized: Self.headline(for: summary)),
            topDish: summary.topDish.map { String(localized: L10n.monthTopDish($0.name, $0.count)) },
            photos: photos
        ))
    }

    /// 料理名を付けていない月は、日数だけを伝える。
    static func headline(for summary: MonthlySummary) -> LocalizedStringResource {
        summary.dishCount == 0
            ? L10n.monthDays(summary.dayCount)
            : L10n.monthDaysAndDishes(summary.dayCount, summary.dishCount)
    }
}
