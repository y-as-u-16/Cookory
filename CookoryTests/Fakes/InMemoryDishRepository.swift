import Foundation
@testable import Cookory

/// テスト用の DishRepository。
@MainActor
final class InMemoryDishRepository: DishRepository {
    private var dishes: [UUID: Dish] = [:]
    private var logs: [UUID: DishLog] = [:]
    private var recipes: [UUID: Recipe] = [:]
    private var numbers: [UUID: Int] = [:]
    private var lastNumber = 0

    var errorToThrow: DomainError?

    /// この件数だけ調理履歴を保存できたら、次から失敗させる。
    var remainingLogSaves: Int?

    /// 料理の削除だけを失敗させる。
    var deletionError: DomainError?

    /// 調理履歴を保存する直前に 1 回だけ割り込ませる処理。
    var interruptionBeforeSavingLog: (() async -> Void)?

    nonisolated init(dishes seedDishes: [Dish] = [], logs seedLogs: [DishLog] = []) {
        for dish in seedDishes {
            dishes[dish.id] = dish
            lastNumber += 1
            numbers[dish.id] = lastNumber
        }
        for log in seedLogs {
            logs[log.id] = log
        }
    }

    func find(id: UUID) async throws -> Dish? {
        try throwIfNeeded()
        return dishes[id]
    }

    func fetchAll() async throws -> [Dish] {
        try throwIfNeeded()
        return dishes.values.sorted { $0.name.value < $1.name.value }
    }

    func find(name: DishName) async throws -> Dish? {
        try throwIfNeeded()
        return dishes.values.first { $0.name == name }
    }

    func save(_ dish: Dish) async throws {
        try throwIfNeeded()
        if numbers[dish.id] == nil {
            lastNumber += 1
            numbers[dish.id] = lastNumber
        }
        dishes[dish.id] = dish
    }

    func number(dishID: UUID) async throws -> Int? {
        try throwIfNeeded()
        return numbers[dishID]
    }

    func delete(id: UUID) async throws {
        try throwIfNeeded()
        if let deletionError { throw deletionError }
        dishes.removeValue(forKey: id)
        numbers.removeValue(forKey: id)
        logs = logs.filter { $0.value.dishID != id }
        recipes.removeValue(forKey: id)
    }

    func fetchLogs(dishID: UUID) async throws -> [DishLog] {
        try throwIfNeeded()
        return logs.values
            .filter { $0.dishID == dishID }
            .sorted { $0.cookedAt > $1.cookedAt }
    }

    func fetchLogs(mealRecordID: UUID) async throws -> [DishLog] {
        try throwIfNeeded()
        return logs.values
            .filter { $0.mealRecordID == mealRecordID }
            .sorted { $0.cookedAt > $1.cookedAt }
    }

    func save(_ log: DishLog) async throws {
        if let remainingLogSaves {
            guard remainingLogSaves > 0 else { throw DomainError.persistenceFailed }
            self.remainingLogSaves = remainingLogSaves - 1
        }
        if let interruption = interruptionBeforeSavingLog {
            interruptionBeforeSavingLog = nil
            await interruption()
        }
        try throwIfNeeded()
        logs[log.id] = log
    }

    func deleteLog(id: UUID) async throws {
        try throwIfNeeded()
        logs.removeValue(forKey: id)
    }

    func findRecipe(dishID: UUID) async throws -> Recipe? {
        try throwIfNeeded()
        return recipes[dishID]
    }

    func save(_ recipe: Recipe) async throws {
        try throwIfNeeded()
        recipes[recipe.dishID] = recipe
    }

    func deleteRecipe(dishID: UUID) async throws {
        try throwIfNeeded()
        recipes.removeValue(forKey: dishID)
    }

    // MARK: - Test helpers

    var dishCount: Int { dishes.count }
    var logCount: Int { logs.count }

    func setError(_ error: DomainError?) {
        errorToThrow = error
    }

    private func throwIfNeeded() throws {
        if let errorToThrow {
            throw errorToThrow
        }
    }
}
