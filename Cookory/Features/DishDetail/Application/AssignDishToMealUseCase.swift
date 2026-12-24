import Foundation

/// 食事記録に料理を紐づける。Dish と DishLog が生まれる唯一の入口。
struct AssignDishToMealUseCase: Sendable {
    private let mealRepository: MealRecordRepository
    private let dishRepository: DishRepository

    init(mealRepository: MealRecordRepository, dishRepository: DishRepository) {
        self.mealRepository = mealRepository
        self.dishRepository = dishRepository
    }

    /// - Returns: 作成された調理履歴。
    /// - Throws: 対象の食事記録が無ければ ``DomainError/notFound(id:)``。
    ///   同じ料理が既に付いていれば ``DomainError/dishAlreadyInMeal``。
    @discardableResult
    func execute(
        mealRecordID: UUID,
        dishName: DishName,
        rating: DishRating? = nil,
        note: String? = nil,
        now: Date = Date()
    ) async throws -> DishLog {
        guard let meal = try await mealRepository.find(id: mealRecordID) else {
            throw DomainError.notFound(id: mealRecordID)
        }

        // 同じ料理名なら既存の Dish を引く。ここで新規作成すると
        // Cookbook に「唐揚げ」が何件も並び、アプリの中核価値が壊れる。
        let dish: Dish
        if let existing = try await dishRepository.find(name: dishName) {
            // 1 回の食卓で同じ料理を 2 件にすると、作った回数が実際より増える。
            let logs = try await dishRepository.fetchLogs(mealRecordID: mealRecordID)
            guard !logs.contains(where: { $0.dishID == existing.id }) else {
                throw DomainError.dishAlreadyInMeal
            }
            dish = existing
        } else {
            dish = Dish(name: dishName, createdAt: now)
            try await dishRepository.save(dish)
        }

        let log = DishLog(
            dishID: dish.id,
            mealRecordID: mealRecordID,
            rating: rating,
            note: note,
            cookedAt: meal.occurredAt
        )
        try await dishRepository.save(log)
        try await mealRepository.save(meal.addingDishLog(log.id, at: now))

        return log
    }
}
