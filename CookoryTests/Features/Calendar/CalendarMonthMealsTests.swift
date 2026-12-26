import Foundation
import Testing
@testable import Cookory

/// 日を選ぶ前に、その月の記録を見せること (#117)。
@MainActor
struct CalendarMonthMealsTests {
    private let query = StubCalendarMealQuery()

    private var tokyo: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }

    private func date(_ iso: String) throws -> Date {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        formatter.timeZone = tokyo.timeZone
        return try #require(formatter.date(from: iso))
    }

    private func makeLoaded() async throws -> CalendarViewModel {
        for day in ["2026-08-05", "2026-08-20", "2026-09-01"] {
            let midnight = try date("\(day) 00:00")
            query.setMeals([MealRecord(occurredAt: try date("\(day) 19:00"))], on: midnight)
        }
        let viewModel = CalendarViewModel(
            query: query,
            deleteMealRecord: DeleteMealRecordUseCase(
                mealRepository: InMemoryMealRecordRepository(),
                dishRepository: InMemoryDishRepository(),
                imageStorage: InMemoryImageStorage()
            ),
            calendar: tokyo,
            now: try date("2026-08-15 12:00")
        )
        await viewModel.load()
        return viewModel
    }

    @Test func 日を選ぶ前は月の記録が並ぶ() async throws {
        let viewModel = try await makeLoaded()

        #expect(viewModel.listedMeals.map(\.meal.occurredAt) == [
            try date("2026-08-20 19:00"), try date("2026-08-05 19:00"),
        ])
    }

    @Test func 日を選ぶとその日だけになり_もう一度押すと戻る() async throws {
        let viewModel = try await makeLoaded()
        let day = try date("2026-08-05 00:00")

        await viewModel.toggleSelection(day)
        #expect(viewModel.listedMeals.count == 1)

        await viewModel.toggleSelection(day)
        #expect(viewModel.selectedDate == nil)
        #expect(viewModel.listedMeals.count == 2)
    }

    @Test func 月を移すとその月の記録に替わる() async throws {
        let viewModel = try await makeLoaded()

        await viewModel.showNextMonth()

        #expect(viewModel.listedMeals.map(\.meal.occurredAt) == [try date("2026-09-01 19:00")])
    }

    @Test func 月を移して読み込めないとき_前の月の記録を残さない() async throws {
        let viewModel = try await makeLoaded()
        query.setError(.persistenceFailed)

        await viewModel.showNextMonth()

        #expect(viewModel.listedMeals.isEmpty)
        #expect(viewModel.errorMessage != nil)
    }

    @Test func 月を読めなかったことは_日を選んでも消えない() async throws {
        let viewModel = try await makeLoaded()
        query.setError(.persistenceFailed)
        await viewModel.load()
        query.setError(nil)

        await viewModel.toggleSelection(try date("2026-08-05 00:00"))
        #expect(viewModel.listedMeals.count == 1)
        #expect(viewModel.errorMessage != nil)

        await viewModel.load()
        #expect(viewModel.errorMessage == nil)
    }

    /// 日のマスの上から払うと、月が移ったあとに元の月の日が押されることがある。
    @Test func 表示していない月の日は選ばれない() async throws {
        let viewModel = try await makeLoaded()
        await viewModel.showNextMonth()

        await viewModel.toggleSelection(try date("2026-08-05 00:00"))

        #expect(viewModel.selectedDate == nil)
    }

    @Test func 月のまとめへは記録のある月の一覧からだけ進める() async throws {
        let viewModel = try await makeLoaded()
        #expect(viewModel.canShowSummary)

        await viewModel.toggleSelection(try date("2026-08-05 00:00"))
        #expect(!viewModel.canShowSummary)

        await viewModel.showPreviousMonth()
        #expect(!viewModel.canShowSummary)
    }

    @Test func 保存先から月の記録を新しい順に読む() async throws {
        let store = try SwiftDataStore.makeInMemory()
        let meals = SwiftDataMealRecordRepository(store: store)
        for time in ["2026-07-31 23:59", "2026-08-01 00:00", "2026-08-31 23:59", "2026-09-01 00:00"] {
            try await meals.save(MealRecord(occurredAt: try date(time)))
        }

        let found = try await SwiftDataCalendarMealQuery(store: store)
            .meals(inMonthOf: try date("2026-08-15 12:00"), calendar: tokyo)

        #expect(found.map(\.meal.occurredAt) == [
            try date("2026-08-31 23:59"), try date("2026-08-01 00:00"),
        ])
    }
}
