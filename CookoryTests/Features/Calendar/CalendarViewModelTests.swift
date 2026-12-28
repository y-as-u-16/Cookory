import Foundation
import Testing
@testable import Cookory

/// 削除を検証しないテスト向けの置き石。
private let stubDelete = DeleteMealRecordUseCase(
    mealRepository: InMemoryMealRecordRepository(),
    dishRepository: InMemoryDishRepository(),
    imageStorage: InMemoryImageStorage()
)

@MainActor
struct CalendarViewModelTests {
    private var tokyo: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }

    private func date(_ iso: String) throws -> Date {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        formatter.timeZone = tokyo.timeZone
        return try #require(formatter.date(from: iso))
    }

    /// まだ来ていない日は今日の記録になるため、その日に足せるようには見せない。
    @Test(arguments: [("2026-08-14 00:00", true), ("2026-08-15 00:00", true), ("2026-08-16 00:00", false)])
    func 今日までの日にだけ追加できる(day: String, isRecordable: Bool) async throws {
        let now = try date("2026-08-15 12:00")
        let viewModel = CalendarViewModel(
            query: StubCalendarMealQuery(), deleteMealRecord: stubDelete, calendar: tokyo, now: now
        )

        await viewModel.select(try date(day))

        #expect(try viewModel.recordableDay(now: now) == (isRecordable ? date(day) : nil))
    }

    @Test func 日を選んでいなければ追加する日は無い() throws {
        let now = try date("2026-08-15 12:00")
        let viewModel = CalendarViewModel(
            query: StubCalendarMealQuery(), deleteMealRecord: stubDelete, calendar: tokyo, now: now
        )

        #expect(viewModel.recordableDay(now: now) == nil)
    }

    @Test func 表示月は起点の月になる() throws {
        let viewModel = CalendarViewModel(
            query: StubCalendarMealQuery(), deleteMealRecord: stubDelete, calendar: tokyo, now: try date("2026-08-15 12:00")
        )

        #expect(viewModel.displayedMonth == (try date("2026-08-01 00:00")))
    }

    @Test func その月の日数だけ並ぶ() throws {
        let viewModel = CalendarViewModel(
            query: StubCalendarMealQuery(), deleteMealRecord: stubDelete, calendar: tokyo, now: try date("2026-08-15 12:00")
        )

        #expect(viewModel.daysInDisplayedMonth.count == 31)
    }

    @Test func 前の月へ移動できる() async throws {
        let viewModel = CalendarViewModel(
            query: StubCalendarMealQuery(), deleteMealRecord: stubDelete, calendar: tokyo, now: try date("2026-08-15 12:00")
        )

        await viewModel.showPreviousMonth()

        #expect(viewModel.displayedMonth == (try date("2026-07-01 00:00")))
        #expect(viewModel.daysInDisplayedMonth.count == 31)
    }

    @Test func 次の月へ移動できる() async throws {
        let viewModel = CalendarViewModel(
            query: StubCalendarMealQuery(), deleteMealRecord: stubDelete, calendar: tokyo, now: try date("2026-08-15 12:00")
        )

        await viewModel.showNextMonth()

        #expect(viewModel.displayedMonth == (try date("2026-09-01 00:00")))
        #expect(viewModel.daysInDisplayedMonth.count == 30)
    }

    @Test func 日付を選ぶとその日の記録が入る() async throws {
        let query = StubCalendarMealQuery()
        let day = try date("2026-08-05 00:00")
        await query.setMeals([MealRecord(occurredAt: try date("2026-08-05 19:00"))], on: day)
        let viewModel = CalendarViewModel(
            query: query, deleteMealRecord: stubDelete, calendar: tokyo, now: try date("2026-08-15 12:00")
        )

        await viewModel.select(try date("2026-08-05 19:00"))

        #expect(viewModel.selectedDate == day)
        #expect(viewModel.selectedDayMeals.count == 1)
    }

    /// 月を移動したら前の月の選択は消す。別の月の記録が残ると誤解を招く。
    @Test func 月を移動すると選択が解除される() async throws {
        let query = StubCalendarMealQuery()
        let day = try date("2026-08-05 00:00")
        await query.setMeals([MealRecord(occurredAt: day)], on: day)
        let viewModel = CalendarViewModel(
            query: query, deleteMealRecord: stubDelete, calendar: tokyo, now: try date("2026-08-15 12:00")
        )
        await viewModel.select(day)

        await viewModel.showNextMonth()

        #expect(viewModel.selectedDate == nil)
        #expect(viewModel.selectedDayMeals.isEmpty)
    }

    @Test func サマリーを日付で引ける() async throws {
        let query = StubCalendarMealQuery()
        let day = try date("2026-08-05 00:00")
        await query.setSummaries(
            [CalendarDaySummary(date: day, mealCount: 2, thumbnailID: nil)], year: 2026, month: 8
        )
        let viewModel = CalendarViewModel(
            query: query, deleteMealRecord: stubDelete, calendar: tokyo, now: try date("2026-08-15 12:00")
        )
        await viewModel.load()

        #expect(viewModel.summary(for: try date("2026-08-05 19:00"))?.mealCount == 2)
        #expect(viewModel.summary(for: try date("2026-08-06 19:00")) == nil)
    }

    @Test func 読み込みに失敗するとメッセージが入る() async throws {
        let query = StubCalendarMealQuery()
        await query.setError(.persistenceFailed)
        let viewModel = CalendarViewModel(
            query: query, deleteMealRecord: stubDelete, calendar: tokyo, now: try date("2026-08-15 12:00")
        )

        await viewModel.load()

        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.errorMessage.map { !String(localized: $0).contains("DomainError") } == true)
    }
}

@MainActor
struct CalendarLayoutTests {
    private var tokyo: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        calendar.firstWeekday = 1
        return calendar
    }

    private func date(_ iso: String) throws -> Date {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        formatter.timeZone = tokyo.timeZone
        return try #require(formatter.date(from: iso))
    }

    /// 空きマスが無いと 1 日が常に左端に来て、曜日と日付がずれる。
    @Test func 月初の曜日に合わせて空きマスが入る() throws {
        // 2026-08-01 は土曜日。日曜始まりなら空きマスは 6 つ。
        let viewModel = CalendarViewModel(
            query: StubCalendarMealQuery(), deleteMealRecord: stubDelete, calendar: tokyo, now: try date("2026-08-15 12:00")
        )

        #expect(viewModel.leadingBlankCount == 6)
    }

    @Test func 月初が週の先頭なら空きマスは0() throws {
        // 2026-11-01 は日曜日。
        let viewModel = CalendarViewModel(
            query: StubCalendarMealQuery(), deleteMealRecord: stubDelete, calendar: tokyo, now: try date("2026-11-15 12:00")
        )

        #expect(viewModel.leadingBlankCount == 0)
    }

    /// firstWeekday はロケールで変わる。月曜始まりでも並びが崩れないこと。
    @Test func 月曜始まりでも空きマスが合う() throws {
        var mondayFirst = tokyo
        mondayFirst.firstWeekday = 2
        let viewModel = CalendarViewModel(
            query: StubCalendarMealQuery(), deleteMealRecord: stubDelete, calendar: mondayFirst, now: try date("2026-08-15 12:00")
        )

        // 土曜日は月曜始まりで 6 番目。空きマスは 5 つ。
        #expect(viewModel.leadingBlankCount == 5)
    }

    @Test func 曜日の見出しは7つある() throws {
        let viewModel = CalendarViewModel(
            query: StubCalendarMealQuery(), deleteMealRecord: stubDelete, calendar: tokyo, now: try date("2026-08-15 12:00")
        )

        #expect(viewModel.weekdaySymbols(locale: .current).count == 7)
    }

    @Test func 曜日の見出しはfirstWeekdayから始まる() throws {
        var mondayFirst = tokyo
        mondayFirst.firstWeekday = 2
        let sundayFirst = CalendarViewModel(
            query: StubCalendarMealQuery(), deleteMealRecord: stubDelete, calendar: tokyo, now: try date("2026-08-15 12:00")
        )
        let mondayStart = CalendarViewModel(
            query: StubCalendarMealQuery(), deleteMealRecord: stubDelete, calendar: mondayFirst, now: try date("2026-08-15 12:00")
        )

        #expect(sundayFirst.weekdaySymbols(locale: .current).first != mondayStart.weekdaySymbols(locale: .current).first)
        #expect(Set(sundayFirst.weekdaySymbols(locale: .current)) == Set(mondayStart.weekdaySymbols(locale: .current)))
    }
}
