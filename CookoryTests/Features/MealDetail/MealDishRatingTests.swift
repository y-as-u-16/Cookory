import Foundation
import Testing
@testable import Cookory

/// 評価とコツを後から付けられること (#95)。
@MainActor
struct MealDishRatingTests {
    private let meals = InMemoryMealRecordRepository()
    private let dishes = InMemoryDishRepository()

    private func makeLoaded(
        dishNames: [String] = ["唐揚げ"], rating: Int? = nil, note: String? = nil
    ) async throws -> MealDetailViewModel {
        let meal = MealRecord(occurredAt: Date(timeIntervalSince1970: 1_000))
        try await meals.save(meal)
        for name in dishNames {
            let dish = Dish(name: try #require(DishName(name)))
            try await dishes.save(dish)
            try await dishes.save(DishLog(
                dishID: dish.id, mealRecordID: meal.id, rating: rating.flatMap(DishRating.init),
                note: note, cookedAt: meal.occurredAt
            ))
        }
        let viewModel = MealDetailViewModel(
            mealID: meal.id,
            getMealDetail: GetMealDetailUseCase(mealRepository: meals, dishRepository: dishes),
            getDishSuggestions: GetDishSuggestionsUseCase(cookbookQuery: StubCookbookQuery()),
            updateMealRecord: UpdateMealRecordUseCase(mealRepository: meals, dishRepository: dishes),
            assignDishToMeal: AssignDishToMealUseCase(mealRepository: meals, dishRepository: dishes),
            deleteMealRecord: DeleteMealRecordUseCase(
                mealRepository: meals, dishRepository: dishes, imageStorage: InMemoryImageStorage()
            ),
            editRecipe: EditRecipeUseCase(dishRepository: dishes, imageStorage: InMemoryImageStorage()),
            removeDishFromMeal: RemoveDishFromMealUseCase(mealRepository: meals, dishRepository: dishes)
        )
        await viewModel.load()
        return viewModel
    }

    private func logID(_ name: String = "唐揚げ", in viewModel: MealDetailViewModel) throws -> UUID {
        try #require(viewModel.detail?.dishes.first { $0.dish.name.value == name }).log.id
    }

    private func savedLog(_ id: UUID, in viewModel: MealDetailViewModel) async throws -> DishLog {
        let mealID = try #require(viewModel.detail?.meal.id)
        return try #require(try await dishes.fetchLogs(mealRecordID: mealID).first { $0.id == id })
    }

    @Test func 評価とコツを保存できる() async throws {
        let viewModel = try await makeLoaded()
        let id = try logID(in: viewModel)

        viewModel.setRating(DishRating(5), for: id)
        viewModel.setTip("片栗粉を多めに", for: id)
        #expect(viewModel.hasUnsavedChanges)
        await viewModel.saveAll()

        let saved = try await savedLog(id, in: viewModel)
        #expect(saved.rating == DishRating(5))
        #expect(saved.note == "片栗粉を多めに")
        #expect(!viewModel.hasUnsavedChanges)
        #expect(viewModel.tip(for: id) == "片栗粉を多めに")
    }

    @Test func 付けた評価とコツを消せる() async throws {
        let viewModel = try await makeLoaded(rating: 4, note: "濃かった")
        let id = try logID(in: viewModel)
        #expect(viewModel.rating(for: id) == DishRating(4))

        viewModel.setRating(nil, for: id)
        viewModel.setTip("", for: id)
        await viewModel.saveAll()

        let saved = try await savedLog(id, in: viewModel)
        #expect(saved.rating == nil)
        #expect(saved.note == nil)
    }

    @Test func 元に戻すと未保存ではなくなる() async throws {
        let viewModel = try await makeLoaded(rating: 4, note: "濃かった")
        let id = try logID(in: viewModel)

        viewModel.setRating(DishRating(2), for: id)
        viewModel.setTip("薄かった", for: id)
        #expect(viewModel.needsDiscardConfirmation)
        viewModel.setRating(DishRating(4), for: id)
        viewModel.setTip("濃かった", for: id)

        #expect(!viewModel.needsDiscardConfirmation)
    }

    @Test func 他の料理の評価は変えない() async throws {
        let viewModel = try await makeLoaded(dishNames: ["唐揚げ", "味噌汁"], rating: 3)
        let changed = try logID(in: viewModel)
        let untouched = try logID("味噌汁", in: viewModel)

        viewModel.setRating(DishRating(1), for: changed)
        await viewModel.saveAll()

        #expect(try await savedLog(untouched, in: viewModel).rating == DishRating(3))
    }

    @Test func 保存に失敗しても入力は残り_やり直せる() async throws {
        let viewModel = try await makeLoaded()
        let id = try logID(in: viewModel)
        viewModel.setRating(DishRating(5), for: id)
        viewModel.setTip("カリッとした", for: id)

        dishes.errorToThrow = .persistenceFailed
        await viewModel.saveAll()

        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.hasUnsavedChanges)
        #expect(viewModel.tip(for: id) == "カリッとした")

        dishes.errorToThrow = nil
        await viewModel.saveAll()

        #expect(viewModel.errorMessage == nil)
        #expect(try await savedLog(id, in: viewModel).rating == DishRating(5))
    }

    /// 1 品目だけ保存できたとき、画面が古い値のままだと、元に戻す入力が保存されない。
    @Test func 途中で失敗しても_保存できた分を元の値に戻せる() async throws {
        let viewModel = try await makeLoaded(dishNames: ["唐揚げ", "味噌汁"], rating: 3)
        let ids = [try logID(in: viewModel), try logID("味噌汁", in: viewModel)]
        for id in ids { viewModel.setRating(DishRating(5), for: id) }
        dishes.remainingLogSaves = 1
        await viewModel.saveAll()
        #expect(viewModel.errorMessage != nil)

        dishes.remainingLogSaves = nil
        for id in ids { viewModel.setRating(DishRating(3), for: id) }
        await viewModel.saveAll()

        for id in ids {
            #expect(try await savedLog(id, in: viewModel).rating == DishRating(3))
        }
    }

    /// 同じ記録は、別のタブでも開いて書ける。
    @Test func 触っていない方は_別の画面で保存した内容を残す() async throws {
        let viewModel = try await makeLoaded(rating: 3, note: "薄い")
        let id = try logID(in: viewModel)
        viewModel.setRating(DishRating(5), for: id)
        let log = try await savedLog(id, in: viewModel)
        try await dishes.save(DishLog(
            id: log.id, dishID: log.dishID, mealRecordID: log.mealRecordID,
            rating: log.rating, note: "塩を足した", cookedAt: log.cookedAt
        ))

        await viewModel.saveAll()

        let saved = try await savedLog(id, in: viewModel)
        #expect(saved.rating == DishRating(5))
        #expect(saved.note == "塩を足した")
    }

    @Test func 片方の料理名だけ保存できたら_その書きかけは残らない() async throws {
        let viewModel = try await makeLoaded(dishNames: ["唐揚げ", "味噌汁"])
        let soup = try #require(viewModel.detail?.dishes.first { $0.dish.name.value == "味噌汁" }).dish
        viewModel.setDishName("豚汁", for: soup.id)
        try await dishes.save(soup.renamed(to: try #require(DishName("豚汁"))))

        await viewModel.load()

        #expect(!viewModel.hasUnsavedChanges)
    }

    /// 前後の空白は保存で落ちる。落ちた分を書きかけと見なすと、印が消えない。
    @Test func 空白つきで保存しても未保存の印は残らない() async throws {
        let viewModel = try await makeLoaded()
        let id = try logID(in: viewModel)

        viewModel.setTip("  カリッとした ", for: id)
        await viewModel.saveAll()

        #expect(!viewModel.hasUnsavedChanges)
        #expect(viewModel.tip(for: id) == "カリッとした")
    }

    @Test func 読み込み直しても書きかけは残る() async throws {
        let viewModel = try await makeLoaded()
        let id = try logID(in: viewModel)
        viewModel.setTip("書きかけ", for: id)

        await viewModel.load()

        #expect(viewModel.tip(for: id) == "書きかけ")
    }

    @Test func 外した料理の書きかけは残らない() async throws {
        let viewModel = try await makeLoaded()
        let entry = try #require(viewModel.detail?.dishes.first)
        viewModel.setRating(DishRating(5), for: entry.log.id)

        await viewModel.removeDish(entry: entry)

        #expect(!viewModel.hasUnsavedChanges)
    }

    @Test func 何回目の記録かが分かる() async throws {
        let dish = Dish(name: try #require(DishName("唐揚げ")))
        try await dishes.save(dish)
        var mealIDs: [UUID] = []
        for day in 1...3 {
            let cookedAt = Date(timeIntervalSince1970: Double(day) * 86_400)
            let meal = MealRecord(occurredAt: cookedAt)
            try await meals.save(meal)
            try await dishes.save(DishLog(dishID: dish.id, mealRecordID: meal.id, cookedAt: cookedAt))
            mealIDs.append(meal.id)
        }
        let useCase = GetMealDetailUseCase(mealRepository: meals, dishRepository: dishes)

        #expect(try await useCase.execute(id: mealIDs[0]).dishes.first?.ordinal == 1)
        #expect(try await useCase.execute(id: mealIDs[2]).dishes.first?.ordinal == 3)
    }
}
