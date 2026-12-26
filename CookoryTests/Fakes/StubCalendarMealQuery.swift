import Foundation
@testable import Cookory

/// テスト用の CalendarMealQuery。返す値を直接指定する。
@MainActor
final class StubCalendarMealQuery: CalendarMealQuery {
    private var summariesByMonth: [String: [CalendarDaySummary]] = [:]
    private var mealsByDay: [Date: [CalendarMeal]] = [:]
    private var errorToThrow: DomainError?

    func daySummaries(
        inMonthOf date: Date, calendar: Calendar
    ) async throws -> [CalendarDaySummary] {
        if let errorToThrow { throw errorToThrow }
        return summariesByMonth["\(calendar.component(.year, from: date))-\(calendar.component(.month, from: date))"] ?? []
    }

    func meals(on date: Date, calendar: Calendar) async throws -> [CalendarMeal] {
        if let errorToThrow { throw errorToThrow }
        return mealsByDay[calendar.startOfDay(for: date)] ?? []
    }

    func meals(inMonthOf date: Date, calendar: Calendar) async throws -> [CalendarMeal] {
        if let errorToThrow { throw errorToThrow }
        return mealsByDay
            .filter { calendar.isDate($0.key, equalTo: date, toGranularity: .month) }
            .flatMap(\.value)
            .sorted { $0.meal.occurredAt > $1.meal.occurredAt }
    }

    func setSummaries(_ summaries: [CalendarDaySummary], year: Int, month: Int) {
        summariesByMonth["\(year)-\(month)"] = summaries
    }

    func setMeals(_ meals: [MealRecord], on day: Date, dishNames: [String] = []) {
        mealsByDay[day] = meals.map { CalendarMeal(meal: $0, dishNames: dishNames) }
    }

    func setCalendarMeals(_ meals: [CalendarMeal], on day: Date) {
        mealsByDay[day] = meals
    }

    func setError(_ error: DomainError?) {
        errorToThrow = error
    }
}
