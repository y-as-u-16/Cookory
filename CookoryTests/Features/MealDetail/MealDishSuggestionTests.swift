import Foundation
import Testing
@testable import Cookory

/// 記録画面で、前に付けた料理名を選んで追加できること。保存先は本物の SwiftData を使う。
@MainActor
struct MealDishSuggestionTests {
    private func makeViewModel(
        for meal: MealRecord, in container: DependencyContainer
    ) async throws -> MealDetailViewModel {
        try await container.mealRepository.save(meal)
        let viewModel = container.makeMealDetailViewModel(mealID: meal.id)
        await viewModel.load()
        return viewModel
    }

    private func record(_ name: String, in container: DependencyContainer) async throws {
        let meal = MealRecord(occurredAt: Date(timeIntervalSinceNow: -86_400))
        try await container.mealRepository.save(meal)
        try await container.assignDishToMeal.execute(
            mealRecordID: meal.id, dishName: try #require(DishName(name))
        )
    }

    private func names(_ viewModel: MealDetailViewModel) -> [String] {
        viewModel.dishSuggestions.map(\.dish.name.value)
    }

    @Test func 候補を選ぶと同じ料理の2回目になる() async throws {
        let container = try DependencyContainer.inMemory()
        try await record("唐揚げ", in: container)
        let viewModel = try await makeViewModel(for: MealRecord(occurredAt: Date()), in: container)
        viewModel.dishNameDraft = "から"

        await viewModel.addSuggestedDish(try #require(viewModel.dishSuggestions.first))

        #expect(viewModel.detail?.dishes.first?.ordinal == 2)
        #expect(viewModel.dishNameDraft.isEmpty)
        #expect(try await container.dishRepository.fetchAll().count == 1)
    }

    @Test func 記録に入っている料理は候補に出ず外すと戻る() async throws {
        let container = try DependencyContainer.inMemory()
        try await record("唐揚げ", in: container)
        try await record("味噌汁", in: container)
        let viewModel = try await makeViewModel(for: MealRecord(occurredAt: Date()), in: container)

        viewModel.dishNameDraft = "唐揚げ"
        await viewModel.addDish()
        #expect(names(viewModel) == ["味噌汁"])

        await viewModel.removeDish(entry: try #require(viewModel.detail?.dishes.first))
        #expect(Set(names(viewModel)) == ["唐揚げ", "味噌汁"])
    }

    @Test func 候補に無い新しい名前も入れられる() async throws {
        let container = try DependencyContainer.inMemory()
        try await record("唐揚げ", in: container)
        let viewModel = try await makeViewModel(for: MealRecord(occurredAt: Date()), in: container)

        viewModel.dishNameDraft = "鶏の唐揚げ"
        await viewModel.addDish()

        #expect(viewModel.detail?.dishes.first?.dish.name.value == "鶏の唐揚げ")
        #expect(viewModel.detail?.dishes.first?.ordinal == 1)
        #expect(try await container.dishRepository.fetchAll().count == 2)
    }

    /// 候補は入力の手助け。読めなくても、記録画面は今までどおり使える。
    @Test func 候補を読めなくても記録画面は開き料理を追加できる() async throws {
        let container = try DependencyContainer.inMemory()
        let query = StubCookbookQuery()
        query.setError(.persistenceFailed)
        let meal = MealRecord(occurredAt: Date())
        try await container.mealRepository.save(meal)
        let viewModel = container.makeMealDetailViewModel(mealID: meal.id, cookbookQuery: query)

        await viewModel.load()
        viewModel.dishNameDraft = "スープ"
        await viewModel.addDish()

        #expect(viewModel.dishSuggestions.isEmpty)
        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.detail?.dishes.count == 1)
    }
}
