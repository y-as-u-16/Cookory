import Foundation

struct GetMonthlySummaryUseCase: Sendable {
    private let query: CalendarMealQuery

    init(query: CalendarMealQuery) {
        self.query = query
    }

    /// - Parameter month: まとめたい月に含まれる日時。
    func execute(month: Date, calendar: Calendar = .current) async throws -> MonthlySummary {
        let start = calendar.startOfMonth(for: month)
        let components = calendar.dateComponents([.year, .month], from: start)
        let meals = try await query.meals(
            year: components.year ?? 0, month: components.month ?? 0, calendar: calendar
        )
        return MonthlySummary(month: start, meals: meals, calendar: calendar)
    }
}
