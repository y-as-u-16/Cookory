import Foundation
import Testing
@testable import Cookory

/// 料理名の入力が通らないとき、直し方の分かる理由が出ること。
@MainActor
struct MealDishNameInputTests {
    private let meals = InMemoryMealRecordRepository()
    private let dishes = InMemoryDishRepository()

    private let tooLongName = String(repeating: "あ", count: DishName.maxLength + 1)

    private func makeLoaded() async throws -> MealDetailViewModel {
        let meal = MealRecord(occurredAt: Date())
        try await meals.save(meal)
        let storage = InMemoryImageStorage()
        let viewModel = MealDetailViewModel(
            mealID: meal.id,
            getMealDetail: GetMealDetailUseCase(mealRepository: meals, dishRepository: dishes),
            getDishSuggestions: GetDishSuggestionsUseCase(cookbookQuery: StubCookbookQuery()),
            updateMealRecord: UpdateMealRecordUseCase(mealRepository: meals, dishRepository: dishes),
            assignDishToMeal: AssignDishToMealUseCase(mealRepository: meals, dishRepository: dishes),
            deleteMealRecord: DeleteMealRecordUseCase(
                mealRepository: meals, dishRepository: dishes, imageStorage: storage
            ),
            editRecipe: EditRecipeUseCase(dishRepository: dishes, imageStorage: storage),
            removeDishFromMeal: RemoveDishFromMealUseCase(mealRepository: meals, dishRepository: dishes)
        )
        await viewModel.load()
        return viewModel
    }

    private func add(_ name: String, to viewModel: MealDetailViewModel) async {
        viewModel.dishNameDraft = name
        await viewModel.addDish()
    }

    // MARK: - 追加欄

    @Test func 長すぎる料理名は入力した時点で理由が出る() async throws {
        let viewModel = try await makeLoaded()

        viewModel.dishNameDraft = tooLongName

        #expect(!viewModel.canAddDish)
        #expect(viewModel.addDishMessage?.key == L10n.errorDishNameTooLong(DishName.maxLength).key)
    }

    @Test func 長すぎる料理名を確定しても入力と理由が残る() async throws {
        let viewModel = try await makeLoaded()

        await add(tooLongName, to: viewModel)

        #expect(viewModel.detail?.dishes.isEmpty == true)
        #expect(viewModel.dishNameDraft == tooLongName)
        #expect(viewModel.addDishMessage?.key == L10n.errorDishNameTooLong(DishName.maxLength).key)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 上限ちょうどの料理名は追加できる() async throws {
        let viewModel = try await makeLoaded()

        await add(String(repeating: "あ", count: DishName.maxLength), to: viewModel)

        #expect(viewModel.detail?.dishes.count == 1)
        #expect(viewModel.addDishMessage == nil)
    }

    /// 確定キーはキーボードを閉じる手段でもある。空のまま押して叱られない。
    @Test func 空のまま確定しても何も起きない() async throws {
        let viewModel = try await makeLoaded()

        await add("  ", to: viewModel)

        #expect(viewModel.detail?.dishes.isEmpty == true)
        #expect(viewModel.addDishMessage == nil)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 同じ料理を追加すると理由が出て2件にならない() async throws {
        let viewModel = try await makeLoaded()
        await add("soup", to: viewModel)

        await add("soup", to: viewModel)

        #expect(viewModel.detail?.dishes.count == 1)
        #expect(viewModel.dishNameDraft == "soup")
        #expect(viewModel.addDishMessage?.key == L10n.errorDishAlreadyAdded.key)
    }

    @Test func 理由は料理名を書き直すと消える() async throws {
        let viewModel = try await makeLoaded()
        await add("soup", to: viewModel)
        await add("soup", to: viewModel)
        try #require(viewModel.addDishMessage != nil)

        viewModel.dishNameDraft = "soup2"

        #expect(viewModel.addDishMessage == nil)
    }

    @Test func 重複していた料理を外すと理由も消える() async throws {
        let viewModel = try await makeLoaded()
        await add("soup", to: viewModel)
        await add("soup", to: viewModel)
        try #require(viewModel.addDishMessage != nil)
        let entry = try #require(viewModel.detail?.dishes.first)

        await viewModel.removeDish(entry: entry)

        #expect(viewModel.addDishMessage == nil)
    }

    /// 重複を弾くようになったため、素早い 2 回押しが「追加済み」と出てはならない。
    @Test func 続けて2回押しても1件だけ追加され理由は出ない() async throws {
        let viewModel = try await makeLoaded()
        viewModel.dishNameDraft = "soup"

        // 1 回目の保存が終わる前に 2 回目が届いた状態を、確実に作る。
        dishes.interruptionBeforeSavingLog = { await viewModel.addDish() }

        await viewModel.addDish()

        #expect(dishes.interruptionBeforeSavingLog == nil)

        #expect(viewModel.detail?.dishes.count == 1)
        #expect(viewModel.addDishMessage == nil)
    }

    // MARK: - 追加済みの料理名

    @Test func 長すぎる名前への変更は理由が出て保存されない() async throws {
        let viewModel = try await makeLoaded()
        await add("soup", to: viewModel)
        let dishID = try #require(viewModel.detail?.dishes.first?.dish.id)

        viewModel.setDishName(tooLongName, for: dishID)
        #expect(viewModel.dishNameMessage(for: dishID)?.key == L10n.errorDishNameTooLong(DishName.maxLength).key)
        await viewModel.saveAll()

        #expect(viewModel.errorMessage?.key == L10n.errorDishNameTooLong(DishName.maxLength).key)
        #expect(try await dishes.find(id: dishID)?.name.value == "soup")
    }

    @Test func 名前を空にして保存すると入力を促す() async throws {
        let viewModel = try await makeLoaded()
        await add("soup", to: viewModel)
        let dishID = try #require(viewModel.detail?.dishes.first?.dish.id)

        viewModel.setDishName(" ", for: dishID)
        await viewModel.saveAll()

        #expect(viewModel.errorMessage?.key == L10n.errorDishNameRequired.key)
    }

    @Test func 既にある名前への変更は重複だと分かる() async throws {
        let viewModel = try await makeLoaded()
        await add("soup", to: viewModel)
        await add("salad", to: viewModel)
        let dishID = try #require(viewModel.detail?.dishes.last?.dish.id)
        let otherName = try #require(viewModel.detail?.dishes.first?.dish.name.value)

        viewModel.setDishName(otherName, for: dishID)
        await viewModel.saveAll()

        #expect(viewModel.errorMessage?.key == L10n.errorDishNameDuplicate.key)
    }
}
