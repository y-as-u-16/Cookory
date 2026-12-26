import Foundation

/// Home 画面の内容を組み立てる。
///
/// Query として分離していない。Repository のメソッドで書けるうちは
/// それでよい（ARCHITECTURE.md #75）。集計が重くなったら昇格させる。
struct GetHomeContentUseCase: Sendable {
    /// 「久しぶり」と見なす日数。
    static let forgottenThresholdDays = 30
    static let recentMealLimit = 10
    static let forgottenDishLimit = 6
    static let lastMonthMealLimit = 10
    /// 「今ごろ」と呼べる幅。1 か月前の日の前後に、この日数ずつ広げる。
    static let lastMonthMarginDays = 3

    private let mealRepository: MealRecordRepository
    private let dishRepository: DishRepository

    init(mealRepository: MealRecordRepository, dishRepository: DishRepository) {
        self.mealRepository = mealRepository
        self.dishRepository = dishRepository
    }

    func execute(now: Date = Date(), calendar: Calendar = .current) async throws -> HomeContent {
        let recent = try await named(mealRepository.fetchRecent(limit: Self.recentMealLimit))
        let dishes = try await dishRepository.fetchAll()
        let week = CookingSummary.week(endingAt: now, calendar: calendar)

        return HomeContent(
            recentMeals: recent,
            latestDish: try await latestDish(of: recent.first),
            lastMonthMeals: try await named(
                lastMonthMeals(excluding: recent.first?.id, now: now, calendar: calendar)
            ),
            forgottenDishes: try await forgottenDishes(
                dishes, now: now, calendar: calendar
            ),
            summary: CookingSummary.make(
                weekMeals: try await mealRepository.fetch(in: week),
                totalRecords: try await mealRepository.count(),
                distinctDishes: dishes.count,
                now: now,
                calendar: calendar
            )
        )
    }

    /// 1 か月前の今日の前後に作ったものを、新しい順に返す。
    ///
    /// 31 日の 1 か月前が無い月は、その月の末日を中心にする。
    private func lastMonthMeals(
        excluding latestID: UUID?, now: Date, calendar: Calendar
    ) async throws -> [MealRecord] {
        guard let center = calendar.date(byAdding: .month, value: -1, to: now) else { return [] }
        let day = calendar.startOfDay(for: center)
        guard let start = calendar.date(byAdding: .day, value: -Self.lastMonthMarginDays, to: day),
              let end = calendar.date(byAdding: .day, value: Self.lastMonthMarginDays + 1, to: day)
        else { return [] }

        return try await mealRepository.fetch(in: start..<end)
            .filter { $0.id != latestID }
            .sorted { $0.distance(to: center) < $1.distance(to: center) }
            .prefix(Self.lastMonthMealLimit)
            .sorted { $0.occurredAt > $1.occurredAt }
    }

    /// 記録に紐づく料理名を解決する。
    private func named(_ meals: [MealRecord]) async throws -> [RecentMeal] {
        var results: [RecentMeal] = []

        for meal in meals {
            var names: [DishName] = []
            for log in try await dishRepository.fetchLogs(mealRecordID: meal.id) {
                if let dish = try await dishRepository.find(id: log.dishID) {
                    names.append(dish.name)
                }
            }
            results.append(RecentMeal(meal: meal, dishNames: names))
        }

        return results
    }

    /// 品数が多い記録では nil。どの料理の番号なのかが伝わらないため。
    private func latestDish(of recent: RecentMeal?) async throws -> LatestDish? {
        guard let recent else { return nil }
        let logs = try await dishRepository.fetchLogs(mealRecordID: recent.id)
        guard logs.count == 1, let log = logs.first,
              let number = try await dishRepository.number(dishID: log.dishID)
        else { return nil }

        let history = try await dishRepository.fetchLogs(dishID: log.dishID)
        return LatestDish(
            number: number,
            cookCount: history.filter { $0.cookedAt <= log.cookedAt }.count
        )
    }

    private func forgottenDishes(
        _ dishes: [Dish], now: Date, calendar: Calendar
    ) async throws -> [ForgottenDish] {
        var candidates: [ForgottenDish] = []

        for dish in dishes {
            // 一度も作っていない料理は「久しぶり」ではない。
            guard let latest = try await dishRepository.fetchLogs(dishID: dish.id).first
            else { continue }

            let days = calendar.dateComponents(
                [.day], from: latest.cookedAt, to: now
            ).day ?? 0
            guard days >= Self.forgottenThresholdDays else { continue }

            let photoID = try await mealRepository
                .find(id: latest.mealRecordID)?.photoIDs.first

            candidates.append(ForgottenDish(
                dish: dish,
                lastCookedAt: latest.cookedAt,
                daysSinceLastCooked: days,
                latestPhotoID: photoID
            ))
        }

        return candidates
            .sorted { $0.daysSinceLastCooked > $1.daysSinceLastCooked }
            .prefix(Self.forgottenDishLimit)
            .map { $0 }
    }
}

private extension MealRecord {
    func distance(to date: Date) -> TimeInterval { abs(occurredAt.timeIntervalSince(date)) }
}
