import Foundation
import Testing
@testable import Cookory

/// 記録の日時の変更と、元の写真の識別子の保存。
struct MealRecordSourceTests {
    private final class BundleToken {}
    private let base = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func 日時を変えると料理の調理日も揃いほかの記録は変わらない() async throws {
        let container = try DependencyContainer.inMemory()
        let meal = MealRecord(occurredAt: base)
        let other = MealRecord(occurredAt: base.addingTimeInterval(60))
        for record in [meal, other] {
            try await container.mealRepository.save(record)
            try await container.assignDishToMeal.execute(
                mealRecordID: record.id, dishName: try #require(DishName("唐揚げ"))
            )
        }
        let newDate = base.addingTimeInterval(-86_400 * 30)

        try await container.updateMealRecord.reschedule(id: meal.id, to: newDate)

        let logs = try await container.dishRepository.fetchLogs(mealRecordID: meal.id)
        let otherLogs = try await container.dishRepository.fetchLogs(mealRecordID: other.id)
        #expect(try await container.mealRepository.find(id: meal.id)?.occurredAt == newDate)
        #expect(logs.map(\.cookedAt) == [newDate])
        #expect(otherLogs.map(\.cookedAt) == [other.occurredAt])
    }

    @Test func 未来の日時は今に直し無い記録は失敗する() async throws {
        let container = try DependencyContainer.inMemory()
        let meal = MealRecord(occurredAt: base)
        try await container.mealRepository.save(meal)

        try await container.updateMealRecord.reschedule(
            id: meal.id, to: base.addingTimeInterval(500), now: base.addingTimeInterval(100)
        )

        #expect(
            try await container.mealRepository.find(id: meal.id)?.occurredAt
                == base.addingTimeInterval(100)
        )
        let unknown = UUID()
        await #expect(throws: DomainError.notFound(id: unknown)) {
            try await container.updateMealRecord.reschedule(id: unknown, to: base)
        }
    }

    @Test func 識別子は料理やメモを足しても残り記録を消すと無くなる() async throws {
        let container = try DependencyContainer.inMemory()
        let meal = MealRecord(occurredAt: base, libraryPhotoIDs: ["A/L0/001", "B"])
        try await container.mealRepository.save(meal)
        try await container.mealRepository.save(MealRecord(occurredAt: base))

        try await container.assignDishToMeal.execute(
            mealRecordID: meal.id, dishName: try #require(DishName("唐揚げ"))
        )
        try await container.updateMealRecord.updateMeal(id: meal.id, mealType: nil, note: "メモ")
        #expect(try await container.photoReferenceQuery.recordedLibraryPhotoIDs() == ["A/L0/001", "B"])

        try await container.deleteMealRecord.execute(id: meal.id)
        #expect(try await container.photoReferenceQuery.recordedLibraryPhotoIDs().isEmpty)
    }

    @Test(arguments: [("dishes-1.0.1", 0), ("dishes-1.0.3", 10)])
    func 前の版の記録を引き継いで識別子を足せる(fixture: String, mealCount: Int) async throws {
        let source = try #require(
            Bundle(for: BundleToken.self).url(forResource: fixture, withExtension: "store")
        )
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("test.store")
        try FileManager.default.copyItem(at: source, to: url)
        let store = try SwiftDataStore.makePersistent(at: url)
        let meals = SwiftDataMealRecordRepository(store: store)
        let query = SwiftDataPhotoReferenceQuery(store: store)

        let before = try await meals.fetchPage(offset: 0, limit: 100)
        #expect(before.count == mealCount)
        #expect(before.allSatisfy { !$0.photoIDs.isEmpty && !$0.dishLogIDs.isEmpty })
        #expect(before.allSatisfy { $0.libraryPhotoIDs.isEmpty })
        #expect(try await query.recordedLibraryPhotoIDs().isEmpty)

        try await meals.save(MealRecord(occurredAt: base, libraryPhotoIDs: ["A"]))
        #expect(try await query.recordedLibraryPhotoIDs() == ["A"])
        #expect(try await meals.count() == before.count + 1)
    }
}
