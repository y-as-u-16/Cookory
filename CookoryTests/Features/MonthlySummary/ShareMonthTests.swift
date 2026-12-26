import Foundation
import ImageIO
import Testing
@testable import Cookory

@MainActor
struct ShareMonthTests {
    private let storage = InMemoryImageStorage()
    private let query = StubCalendarMealQuery()
    private let month = Calendar.current.startOfMonth(for: Date(timeIntervalSince1970: 1_700_000_000))

    private func makeViewModel() -> MonthlySummaryViewModel {
        MonthlySummaryViewModel(
            month: month,
            getMonthlySummary: GetMonthlySummaryUseCase(query: query),
            shareMonth: ShareMonthUseCase(imageStorage: storage)
        )
    }

    private func record(_ count: Int, dishNames: [String] = []) async throws {
        var meals: [MealRecord] = []
        for _ in 0..<count {
            let asset = try await storage.save(TestPhoto.jpeg())
            meals.append(MealRecord(occurredAt: month, photoIDs: [asset.id]))
        }
        query.setMeals(meals, on: month, dishNames: dishNames)
    }

    private func size(of data: Data) throws -> [Int] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        return [image.width, image.height]
    }

    @Test(arguments: [1, 2, 4, 5, 9, 60])
    func 何件の月でも画像にできる(count: Int) async throws {
        try await record(count, dishNames: [String(repeating: "あ", count: DishName.maxLength)])
        let viewModel = makeViewModel()
        await viewModel.load()

        await viewModel.prepareShare(locale: Locale(identifier: "ja_JP"))

        #expect(try size(of: try #require(viewModel.shareImage?.data)) == [1080, 1920])
        #expect(viewModel.shareError == nil)
    }

    @Test func 記録の無い月は共有できない() async {
        let viewModel = makeViewModel()
        await viewModel.load()

        await viewModel.prepareShare(locale: .current)

        #expect(!viewModel.canShare)
        #expect(viewModel.shareImage == nil)
    }

    @Test func 写真が読めなくても言葉だけで共有できる() async throws {
        try await record(3)
        storage.setError(.imageStorageFailed)
        let viewModel = makeViewModel()
        await viewModel.load()

        await viewModel.prepareShare(locale: .current)

        #expect(viewModel.shareImage != nil)
    }

    @Test func 月を読めなければ知らせ読めれば戻る() async throws {
        try await record(1)
        query.setError(.persistenceFailed)
        let viewModel = makeViewModel()
        await viewModel.load()
        #expect(viewModel.state == .failed(L10n.errorLoad))
        #expect(!viewModel.canShare)

        query.setError(nil)
        await viewModel.load()
        #expect(viewModel.summary?.mealCount == 1)
    }

    @Test func 料理名の無い月は日数だけを伝える() throws {
        let unnamed = MonthlySummary(
            month: month, meals: [CalendarMeal(meal: MealRecord(occurredAt: month), dishNames: [])],
            calendar: .current
        )
        let named = MonthlySummary(
            month: month, meals: [CalendarMeal(meal: MealRecord(occurredAt: month), dishNames: ["唐揚げ"])],
            calendar: .current
        )

        #expect(ShareMonthUseCase.headline(for: unnamed).key == L10n.monthDays(1).key)
        #expect(ShareMonthUseCase.headline(for: named).key == L10n.monthDaysAndDishes(1, 1).key)
    }

    @Test func 写真の段の分け方() {
        #expect(MonthShareImageRenderer.rows(count: 0) == [0..<1])
        #expect(MonthShareImageRenderer.rows(count: 1) == [0..<1])
        #expect(MonthShareImageRenderer.rows(count: 3) == [0..<2, 2..<3])
        #expect(MonthShareImageRenderer.rows(count: 5) == [0..<3, 3..<5])
        #expect(MonthShareImageRenderer.rows(count: 9) == [0..<3, 3..<6, 6..<9])
    }
}
