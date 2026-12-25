import Foundation
import SwiftData

/// CalendarMealQuery の SwiftData 実装。
struct SwiftDataCalendarMealQuery: CalendarMealQuery {
    private let store: SwiftDataStore

    init(store: SwiftDataStore) {
        self.store = store
    }

    func daySummaries(
        year: Int, month: Int, calendar: Calendar
    ) async throws -> [CalendarDaySummary] {
        guard let range = Self.monthRange(year: year, month: month, calendar: calendar) else {
            return []
        }

        // 日単位に畳む。境界の判定は渡された calendar のタイムゾーンに従う。
        let byDay = try await withPersistenceError {
            let start = range.start
            let end = range.end
            return try await store.perform { context in
                let models = try context.fetch(FetchDescriptor<MealRecordModel>(
                    predicate: #Predicate { $0.occurredAt >= start && $0.occurredAt < end },
                    sortBy: [SortDescriptor(\.occurredAt)]
                ))

                var byDay: [Date: (count: Int, thumbnailID: UUID?)] = [:]
                for model in models {
                    let day = calendar.startOfDay(for: model.occurredAt)
                    let existing = byDay[day]
                    byDay[day] = (
                        count: (existing?.count ?? 0) + 1,
                        thumbnailID: existing?.thumbnailID ?? model.photoIDs.first
                    )
                }
                return byDay
            }
        }

        return byDay
            .map { CalendarDaySummary(date: $0.key, mealCount: $0.value.count, thumbnailID: $0.value.thumbnailID) }
            .sorted { $0.date < $1.date }
    }

    func meals(on date: Date, calendar: Calendar) async throws -> [CalendarMeal] {
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return try await meals(from: start, to: end, order: .forward)
    }

    func meals(year: Int, month: Int, calendar: Calendar) async throws -> [CalendarMeal] {
        guard let range = Self.monthRange(year: year, month: month, calendar: calendar) else {
            return []
        }
        return try await meals(from: range.start, to: range.end, order: .reverse)
    }

    private func meals(from start: Date, to end: Date, order: SortOrder) async throws -> [CalendarMeal] {
        try await withPersistenceError {
            try await store.perform { context -> [CalendarMeal] in
                let meals = try context.fetch(FetchDescriptor<MealRecordModel>(
                    predicate: #Predicate { $0.occurredAt >= start && $0.occurredAt < end },
                    sortBy: [SortDescriptor(\.occurredAt, order: order)]
                ))
                guard !meals.isEmpty else { return [] }

                // 記録ごとに履歴を引くと件数ぶんクエリが飛ぶ。まとめて読む。
                let mealIDs = Set(meals.map(\.id))
                let logs = try context.fetch(FetchDescriptor<DishLogModel>(
                    predicate: #Predicate { mealIDs.contains($0.mealRecordID) },
                    sortBy: [SortDescriptor(\.cookedAt)]
                ))

                let dishIDs = Set(logs.map(\.dishID))
                let dishes = try context.fetch(FetchDescriptor<DishModel>(
                    predicate: #Predicate { dishIDs.contains($0.id) }
                ))
                let nameByDish = Dictionary(
                    dishes.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first }
                )

                var namesByMeal: [UUID: [String]] = [:]
                for log in logs {
                    guard let name = nameByDish[log.dishID] else { continue }
                    namesByMeal[log.mealRecordID, default: []].append(name)
                }

                return meals.map {
                    CalendarMeal(meal: $0.toDomain(), dishNames: namesByMeal[$0.id] ?? [])
                }
            }
        }
    }

    /// 月の開始と終了。端末のタイムゾーン設定で表示がずれないよう calendar を使う。
    static func monthRange(
        year: Int, month: Int, calendar: Calendar
    ) -> (start: Date, end: Date)? {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = 1
        guard let start = calendar.date(from: components),
              let end = calendar.date(byAdding: .month, value: 1, to: start) else { return nil }
        return (start, end)
    }
}
