import Foundation
import Testing
@testable import Cookory

@MainActor
struct DeleteDishUseCaseTests {
    private let dishes = InMemoryDishRepository()
    private let storage = InMemoryImageStorage()

    private var useCase: DeleteDishUseCase {
        DeleteDishUseCase(dishRepository: dishes, imageStorage: storage)
    }

    private func savedDish() async throws -> Dish {
        let dish = Dish(name: try #require(DishName("唐揚げ")))
        try await dishes.save(dish)
        return dish
    }

    @Test func 料理とレシピと貼った画像が消える() async throws {
        let dish = try await savedDish()
        let photo = try await storage.save(Data([1]))
        try await dishes.save(Recipe(dishID: dish.id).addingPhotos([photo.id], at: Date()))

        try await useCase.execute(id: dish.id)

        #expect(dishes.dishCount == 0)
        #expect(try await dishes.findRecipe(dishID: dish.id) == nil)
        #expect(storage.savedCount == 0)
    }

    /// 記録のある料理を消すと、その日の記録から料理が抜け落ちる。
    @Test func 記録がある料理は消せない() async throws {
        let dish = try await savedDish()
        try await dishes.save(DishLog(dishID: dish.id, mealRecordID: UUID(), cookedAt: Date()))

        await #expect(throws: DomainError.self) { try await useCase.execute(id: dish.id) }

        #expect(dishes.dishCount == 1)
        #expect(dishes.logCount == 1)
    }

    @Test func 画像を消せなくても料理は消える() async throws {
        let dish = try await savedDish()
        let photo = try await storage.save(Data([1]))
        try await dishes.save(Recipe(dishID: dish.id).addingPhotos([photo.id], at: Date()))
        storage.rejectDeletion(of: photo.id)

        try await useCase.execute(id: dish.id)

        #expect(dishes.dishCount == 0)
    }

    /// 先に画像を消すと、料理が残ったのに画像だけ失われる。
    @Test func 料理を消せなければ画像も残る() async throws {
        let dish = try await savedDish()
        let photo = try await storage.save(Data([1]))
        try await dishes.save(Recipe(dishID: dish.id).addingPhotos([photo.id], at: Date()))
        dishes.deletionError = .persistenceFailed

        await #expect(throws: DomainError.self) { try await useCase.execute(id: dish.id) }

        #expect(storage.savedCount == 1)
    }

    @Test func すでに無い料理を消しても失敗しない() async throws {
        try await useCase.execute(id: UUID())

        #expect(dishes.dishCount == 0)
    }
}
