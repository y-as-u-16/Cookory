import Foundation
import Testing
@testable import Cookory

/// 記録画面の書きかけが、再読み込みや他の画面での保存と混ざっても壊れないことを確かめる。
@MainActor
struct MealDetailDraftTests {
    private let meals = InMemoryMealRecordRepository()
    private let dishes = InMemoryDishRepository()

    private func make(mealID: UUID) -> MealDetailViewModel {
        MealDetailViewModel(
            mealID: mealID,
            getMealDetail: GetMealDetailUseCase(mealRepository: meals, dishRepository: dishes),
            updateMealRecord: UpdateMealRecordUseCase(mealRepository: meals, dishRepository: dishes),
            assignDishToMeal: AssignDishToMealUseCase(mealRepository: meals, dishRepository: dishes),
            deleteMealRecord: DeleteMealRecordUseCase(
                mealRepository: meals, dishRepository: dishes, imageStorage: InMemoryImageStorage()
            ),
            editRecipe: EditRecipeUseCase(
                dishRepository: dishes, imageStorage: InMemoryImageStorage()
            ),
            removeDishFromMeal: RemoveDishFromMealUseCase(
                mealRepository: meals, dishRepository: dishes
            )
        )
    }

    private func makeLoaded(note: String? = nil) async throws -> (MealDetailViewModel, MealRecord) {
        let meal = MealRecord(occurredAt: Date(), note: note)
        try await meals.save(meal)
        let viewModel = make(mealID: meal.id)
        await viewModel.load()
        return (viewModel, meal)
    }

    private func addDish(_ name: String, to viewModel: MealDetailViewModel) async throws -> MealDishEntry {
        viewModel.dishNameDraft = name
        await viewModel.addDish()
        return try #require(viewModel.detail?.dishes.first { $0.dish.name.value == name })
    }

    // MARK: - 他の画面で保存されたレシピ (#91)

    @Test func 作り方画面で直した材料は記録画面の保存で戻らない() async throws {
        let (viewModel, _) = try await makeLoaded()
        let dishID = try await addDish("唐揚げ", to: viewModel).dish.id
        viewModel.recipeDraft(for: dishID).ingredients = "OLD"
        await viewModel.saveAll()

        try await dishes.save(Recipe(dishID: dishID, ingredients: "NEW"))
        await viewModel.load()
        #expect(viewModel.recipeDraft(for: dishID).ingredients == "NEW")
        #expect(!viewModel.hasUnsavedChanges)

        viewModel.recipeDraft(for: dishID).steps = "STEP"
        await viewModel.saveAll()

        let saved = try await dishes.findRecipe(dishID: dishID)
        #expect(saved?.ingredients == "NEW")
        #expect(saved?.steps == "STEP")
    }

    @Test func 他の画面で保存されても書きかけの欄は残る() async throws {
        let (viewModel, _) = try await makeLoaded()
        let dishID = try await addDish("唐揚げ", to: viewModel).dish.id
        viewModel.recipeDraft(for: dishID).steps = "書きかけ"

        try await dishes.save(Recipe(dishID: dishID, ingredients: "NEW", steps: "他の手順"))
        await viewModel.load()

        #expect(viewModel.recipeDraft(for: dishID).ingredients == "NEW")
        #expect(viewModel.recipeDraft(for: dishID).steps == "書きかけ")
        #expect(viewModel.hasUnsavedChanges)
    }

    /// 別のタブで直した場合など、読み直す機会が無いまま保存することがある。
    @Test func 読み直さずに保存しても触っていない欄は上書きしない() async throws {
        let (viewModel, _) = try await makeLoaded()
        let dishID = try await addDish("唐揚げ", to: viewModel).dish.id
        viewModel.recipeDraft(for: dishID).ingredients = "OLD"
        await viewModel.saveAll()

        try await dishes.save(Recipe(dishID: dishID, ingredients: "NEW"))
        viewModel.recipeDraft(for: dishID).steps = "STEP"
        await viewModel.saveAll()

        let saved = try await dishes.findRecipe(dishID: dishID)
        #expect(saved?.ingredients == "NEW")
        #expect(saved?.steps == "STEP")
    }

    // MARK: - 消したメモ (#97)

    @Test func 消したメモは料理を追加しても戻らない() async throws {
        let (viewModel, meal) = try await makeLoaded(note: "memo1")

        viewModel.noteDraft = ""
        _ = try await addDish("唐揚げ", to: viewModel)

        #expect(viewModel.noteDraft.isEmpty)
        #expect(viewModel.hasUnsavedChanges)

        await viewModel.saveAll()
        #expect(try await meals.find(id: meal.id)?.note == nil)
        #expect(!viewModel.hasUnsavedChanges)
    }

    /// 保存時に前後の空白が落ちる。画面と保存値がずれると未保存の印が消えない。
    @Test func 末尾の改行ごと保存しても未保存の印は残らない() async throws {
        let (viewModel, _) = try await makeLoaded()
        let dishID = try await addDish("唐揚げ", to: viewModel).dish.id

        viewModel.noteDraft = "美味しかった\n"
        viewModel.recipeDraft(for: dishID).ingredients = "鶏もも肉\n"
        await viewModel.saveAll()

        #expect(!viewModel.hasUnsavedChanges)
        #expect(viewModel.noteDraft == "美味しかった")
        #expect(viewModel.recipeDraft(for: dishID).ingredients == "鶏もも肉")
    }

    // MARK: - 外した料理の名前 (#98)

    @Test func 名前を空にした料理を外したあとも保存できる() async throws {
        let (viewModel, meal) = try await makeLoaded()
        let entry = try await addDish("soup", to: viewModel)
        viewModel.setDishName("", for: entry.dish.id)

        await viewModel.removeDish(entry: entry)
        #expect(!viewModel.hasUnsavedChanges)
        viewModel.noteDraft = "メモ"
        await viewModel.saveAll()

        #expect(viewModel.errorMessage == nil)
        #expect(!viewModel.hasUnsavedChanges)
        #expect(try await meals.find(id: meal.id)?.note == "メモ")
    }

    @Test func 外した料理の名前は書き換えない() async throws {
        let (viewModel, _) = try await makeLoaded()
        let entry = try await addDish("soup", to: viewModel)
        viewModel.setDishName("stew", for: entry.dish.id)

        await viewModel.removeDish(entry: entry)
        viewModel.noteDraft = "メモ"
        await viewModel.saveAll()

        #expect(try await dishes.find(id: entry.dish.id)?.name.value == "soup")
    }

    @Test func 外した料理のレシピは書き換えない() async throws {
        let (viewModel, _) = try await makeLoaded()
        let entry = try await addDish("soup", to: viewModel)
        viewModel.recipeDraft(for: entry.dish.id).steps = "書きかけ"

        await viewModel.removeDish(entry: entry)
        #expect(!viewModel.needsDiscardConfirmation)
        viewModel.noteDraft = "メモ"
        await viewModel.saveAll()

        #expect(try await dishes.findRecipe(dishID: entry.dish.id) == nil)
    }

    /// 同じ料理を 2 回付けた記録では、片方を外しても料理は画面に残る。
    @Test func 同じ料理がまだ残っていれば書きかけを捨てない() async throws {
        let (viewModel, _) = try await makeLoaded()
        _ = try await addDish("soup", to: viewModel)
        let entry = try await addDish("soup", to: viewModel)
        viewModel.setDishName("stew", for: entry.dish.id)
        viewModel.recipeDraft(for: entry.dish.id).steps = "書きかけ"

        await viewModel.removeDish(entry: entry)

        #expect(viewModel.dishName(for: entry.dish.id) == "stew")
        #expect(viewModel.recipeDraft(for: entry.dish.id).steps == "書きかけ")
    }

    /// 外す処理が途中で失敗しても、あとの再読み込みで行が消えれば下書きも消す。
    @Test func 画面から消えた料理の下書きは再読み込みで捨てる() async throws {
        let (viewModel, _) = try await makeLoaded()
        let entry = try await addDish("soup", to: viewModel)
        viewModel.setDishName("", for: entry.dish.id)

        try await dishes.deleteLog(id: entry.log.id)
        await viewModel.load()

        #expect(!viewModel.hasUnsavedChanges)
        #expect(viewModel.expandedDishID == nil)
    }

    // MARK: - 戻るときの確認 (#94)

    @Test func 捨てると保存済みの内容に戻る() async throws {
        let (viewModel, _) = try await makeLoaded(note: "memo1")
        let dishID = try await addDish("唐揚げ", to: viewModel).dish.id
        viewModel.recipeDraft(for: dishID).ingredients = "鶏もも肉"
        await viewModel.saveAll()

        viewModel.noteDraft = "書きかけ"
        viewModel.dishNameDraft = "サラダ"
        viewModel.setDishName("から揚げ", for: dishID)
        viewModel.recipeDraft(for: dishID).ingredients = "書きかけ"
        viewModel.recipeDraft(for: dishID).linkURL = "https://example.com"
        viewModel.discardInput()

        #expect(!viewModel.needsDiscardConfirmation)
        #expect(viewModel.noteDraft == "memo1")
        #expect(viewModel.dishName(for: dishID) == "唐揚げ")
        #expect(viewModel.recipeDraft(for: dishID).ingredients == "鶏もも肉")
    }

    @Test func 記録が消えていれば確認は要らない() async throws {
        let (viewModel, meal) = try await makeLoaded()
        viewModel.noteDraft = "書きかけ"

        try await meals.delete(id: meal.id)
        await viewModel.load()

        #expect(!viewModel.needsDiscardConfirmation)
    }

    /// 一時的な失敗で捨てると、書きかけを守る意味がなくなる。
    @Test func 読み込みに失敗しただけなら書きかけは残る() async throws {
        let (viewModel, _) = try await makeLoaded()
        viewModel.noteDraft = "書きかけ"

        await meals.setError(.persistenceFailed)
        await viewModel.load()

        #expect(viewModel.noteDraft == "書きかけ")
        #expect(viewModel.needsDiscardConfirmation)
    }

    @Test func 開いただけなら確認は要らない() async throws {
        let (viewModel, _) = try await makeLoaded(note: "memo1")
        _ = try await addDish("唐揚げ", to: viewModel)

        #expect(!viewModel.needsDiscardConfirmation)
    }

    @Test func 書きかけがあると確認が要り_保存すると要らなくなる() async throws {
        let (viewModel, _) = try await makeLoaded()

        viewModel.noteDraft = "書きかけ"
        #expect(viewModel.needsDiscardConfirmation)

        await viewModel.saveAll()
        #expect(!viewModel.needsDiscardConfirmation)
    }

    @Test func 保存に失敗したら確認が要るまま() async throws {
        let (viewModel, _) = try await makeLoaded()
        viewModel.noteDraft = "書きかけ"

        await meals.setError(.persistenceFailed)
        await viewModel.saveAll()

        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.needsDiscardConfirmation)
    }

    @Test func レシピの保存に失敗したら書きかけも確認も残る() async throws {
        let (viewModel, _) = try await makeLoaded()
        let dishID = try await addDish("唐揚げ", to: viewModel).dish.id
        viewModel.recipeDraft(for: dishID).steps = "書きかけ"

        await dishes.setError(.persistenceFailed)
        await viewModel.saveAll()

        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.recipeDraft(for: dishID).steps == "書きかけ")
        #expect(viewModel.needsDiscardConfirmation)
    }

    /// 保存ボタンの対象ではないが、戻れば消える点は同じ。
    @Test func 追加していない料理名やリンクも確認の対象になる() async throws {
        let (viewModel, _) = try await makeLoaded()
        let dishID = try await addDish("唐揚げ", to: viewModel).dish.id

        viewModel.dishNameDraft = "サラダ"
        #expect(viewModel.needsDiscardConfirmation)
        viewModel.dishNameDraft = " "
        #expect(!viewModel.needsDiscardConfirmation)

        viewModel.recipeDraft(for: dishID).linkURL = "https://example.com"
        #expect(viewModel.needsDiscardConfirmation)
        #expect(!viewModel.hasUnsavedChanges)

        viewModel.recipeDraft(for: dishID).linkURL = ""
        viewModel.recipeDraft(for: dishID).linkTitle = "参考動画"
        #expect(viewModel.needsDiscardConfirmation)
    }
}
