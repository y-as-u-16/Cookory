import Foundation
import Testing
@testable import Cookory

/// 記録したあとに、日時を自分で直せること。
@MainActor
struct MealDateEditingTests {
    private let saved = Date(timeIntervalSince1970: 1_700_000_000)

    private func makeLoaded(
        in container: DependencyContainer
    ) async throws -> (MealDetailViewModel, UUID) {
        let meal = MealRecord(occurredAt: saved)
        try await container.mealRepository.save(meal)
        try await container.assignDishToMeal.execute(
            mealRecordID: meal.id, dishName: try #require(DishName("唐揚げ"))
        )
        let viewModel = container.makeMealDetailViewModel(mealID: meal.id)
        await viewModel.load()
        return (viewModel, meal.id)
    }

    @Test func 直した日時は保存を押すまで反映しない() async throws {
        let container = try DependencyContainer.inMemory()
        let (viewModel, id) = try await makeLoaded(in: container)
        let newDate = saved.addingTimeInterval(-86_400)

        viewModel.setOccurredAt(newDate)
        #expect(viewModel.hasUnsavedChanges)
        #expect(viewModel.needsDiscardConfirmation)
        #expect(try await container.mealRepository.find(id: id)?.occurredAt == saved)

        await viewModel.saveAll()
        #expect(!viewModel.hasUnsavedChanges)
        #expect(viewModel.detail?.meal.occurredAt == newDate)
        #expect(viewModel.detail?.dishes.first?.log.cookedAt == newDate)
    }

    @Test func 元に戻すと変更なしになる() async throws {
        let container = try DependencyContainer.inMemory()
        let (viewModel, _) = try await makeLoaded(in: container)

        viewModel.setOccurredAt(saved.addingTimeInterval(-86_400))
        viewModel.setOccurredAt(saved)

        #expect(!viewModel.hasUnsavedChanges)
        #expect(viewModel.occurredAt == saved)
    }

    @Test func まだ来ていない日時は今に直す() async throws {
        let container = try DependencyContainer.inMemory()
        let (viewModel, _) = try await makeLoaded(in: container)
        let now = Date()

        viewModel.setOccurredAt(now.addingTimeInterval(86_400), now: now)

        #expect(viewModel.occurredAt == now)
    }

    @Test func ほかの入力と一緒に保存できる() async throws {
        let container = try DependencyContainer.inMemory()
        let (viewModel, _) = try await makeLoaded(in: container)
        let logID = try #require(viewModel.detail?.dishes.first?.log.id)
        let newDate = saved.addingTimeInterval(-86_400)

        viewModel.setOccurredAt(newDate)
        viewModel.noteDraft = "友達が来た"
        viewModel.setTip("塩を減らす", for: logID)
        await viewModel.saveAll()

        #expect(viewModel.detail?.meal.note == "友達が来た")
        #expect(viewModel.detail?.dishes.first?.log.note == "塩を減らす")
        #expect(viewModel.detail?.dishes.first?.log.cookedAt == newDate)
    }

    @Test func 保存に失敗しても直した日時は残る() async throws {
        let container = try DependencyContainer.inMemory()
        let (viewModel, id) = try await makeLoaded(in: container)
        let newDate = saved.addingTimeInterval(-86_400)
        viewModel.setOccurredAt(newDate)
        try await container.mealRepository.delete(id: id)

        await viewModel.saveAll()

        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.occurredAt == newDate)
    }
}
