import Foundation
@testable import Cookory

/// テスト用の MealRecordRepository。
///
/// @MainActor で直列化するのは、アプリの protocol が既定で MainActor に隔離され、
/// Xcode 27 では actor から準拠できないため。ほかの Fake も同じ理由。
@MainActor
final class InMemoryMealRecordRepository: MealRecordRepository {
    private var storage: [UUID: MealRecord] = [:]

    /// 次の操作で投げるエラー。異常系のテストで注入する。
    var errorToThrow: DomainError?

    nonisolated init(seed: [MealRecord] = []) {
        for record in seed {
            storage[record.id] = record
        }
    }

    func find(id: UUID) async throws -> MealRecord? {
        try throwIfNeeded()
        return storage[id]
    }

    func find(ids: [UUID]) async throws -> [UUID: MealRecord] {
        try throwIfNeeded()
        return storage.filter { ids.contains($0.key) }
    }

    func fetchRecent(limit: Int) async throws -> [MealRecord] {
        try throwIfNeeded()
        return storage.values
            .sorted { $0.occurredAt > $1.occurredAt }
            .prefix(limit)
            .map { $0 }
    }

    func fetchPage(offset: Int, limit: Int) async throws -> [MealRecord] {
        try throwIfNeeded()
        guard limit > 0 else { return [] }
        return storage.values
            .sorted { $0.occurredAt < $1.occurredAt }
            .dropFirst(offset)
            .prefix(limit)
            .map { $0 }
    }

    func fetch(in period: Range<Date>) async throws -> [MealRecord] {
        try throwIfNeeded()
        return storage.values
            .filter { period.contains($0.occurredAt) }
            .sorted { $0.occurredAt < $1.occurredAt }
    }

    func count() async throws -> Int {
        try throwIfNeeded()
        return storage.count
    }

    func save(_ meal: MealRecord) async throws {
        try throwIfNeeded()
        storage[meal.id] = meal
    }

    /// 調理日は別の Fake が持つので揃えない。揃うことは SwiftData の実装で確かめる。
    func reschedule(id: UUID, to occurredAt: Date, at date: Date) async throws {
        try throwIfNeeded()
        guard let meal = storage[id] else { throw DomainError.notFound(id: id) }
        storage[id] = meal.rescheduled(to: occurredAt, at: date)
    }

    func delete(id: UUID) async throws {
        try throwIfNeeded()
        storage.removeValue(forKey: id)
    }

    // MARK: - Test helpers

    var count: Int { storage.count }

    func setError(_ error: DomainError?) {
        errorToThrow = error
    }

    private func throwIfNeeded() throws {
        if let errorToThrow {
            throw errorToThrow
        }
    }
}
