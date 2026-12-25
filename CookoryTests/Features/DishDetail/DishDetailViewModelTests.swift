import Foundation
import Testing
@testable import Cookory

@MainActor
struct DishDetailViewModelTests {
    private func make(
        dishes: InMemoryDishRepository = InMemoryDishRepository(),
        meals: InMemoryMealRecordRepository = InMemoryMealRecordRepository(),
        dishID: UUID
    ) -> DishDetailViewModel {
        {
            let history = GetDishHistoryUseCase(dishRepository: dishes, mealRepository: meals)
            return DishDetailViewModel(
                dishID: dishID,
                getDishHistory: history,
                shareDish: ShareDishUseCase(
                    getDishHistory: history, imageStorage: InMemoryImageStorage()
                ),
                deleteDish: DeleteDishUseCase(
                    dishRepository: dishes, imageStorage: InMemoryImageStorage()
                )
            )
        }()
    }

    private func name(_ raw: String) throws -> DishName {
        try #require(DishName(raw))
    }

    @Test func 初期状態はloading() {
        #expect(make(dishID: UUID()).state == .loading)
    }

    @Test func 読み込むと履歴が入る() async throws {
        let dishes = InMemoryDishRepository()
        let dish = Dish(name: try name("唐揚げ"))
        try await dishes.save(dish)
        try await dishes.save(DishLog(dishID: dish.id, mealRecordID: UUID(), cookedAt: Date()))
        let viewModel = make(dishes: dishes, dishID: dish.id)

        await viewModel.load()

        #expect(viewModel.history?.cookCount == 1)
    }

    @Test func 存在しない料理ではfailedになる() async {
        let viewModel = make(dishID: UUID())

        await viewModel.load()

        guard case .failed(let message) = viewModel.state else {
            Issue.record("failed になっていません")
            return
        }
        #expect(!String(localized: message).contains("DomainError"))
    }

    @Test func お気に入りを切り替えられる() async throws {
        let dishes = InMemoryDishRepository()
        let dish = Dish(name: try name("唐揚げ"))
        try await dishes.save(dish)
        let viewModel = make(dishes: dishes, dishID: dish.id)
        await viewModel.load()

        await viewModel.toggleFavorite()

        #expect(viewModel.history?.dish.isFavorite == true)
    }

    /// お気に入りの切り替えで履歴が消えない。
    @Test func お気に入り切り替えで履歴が保たれる() async throws {
        let dishes = InMemoryDishRepository()
        let dish = Dish(name: try name("唐揚げ"))
        try await dishes.save(dish)
        try await dishes.save(DishLog(dishID: dish.id, mealRecordID: UUID(), cookedAt: Date()))
        let viewModel = make(dishes: dishes, dishID: dish.id)
        await viewModel.load()

        await viewModel.toggleFavorite()

        #expect(viewModel.history?.cookCount == 1)
    }

    @Test func 読み込み前のお気に入り操作は何もしない() async throws {
        let dishes = InMemoryDishRepository()
        let dish = Dish(name: try name("唐揚げ"))
        try await dishes.save(dish)
        let viewModel = make(dishes: dishes, dishID: dish.id)

        await viewModel.toggleFavorite()

        #expect(viewModel.state == .loading)
        #expect(try await dishes.find(id: dish.id)?.isFavorite == false)
    }

    @Test func 記録のない料理だけ消せる() async throws {
        let dishes = InMemoryDishRepository()
        let unused = Dish(name: try name("スープ"))
        let cooked = Dish(name: try name("唐揚げ"))
        try await dishes.save(unused)
        try await dishes.save(cooked)
        try await dishes.save(DishLog(dishID: cooked.id, mealRecordID: UUID(), cookedAt: Date()))
        let unusedModel = make(dishes: dishes, dishID: unused.id)
        let cookedModel = make(dishes: dishes, dishID: cooked.id)

        #expect(!unusedModel.canDelete)
        await unusedModel.load()
        await cookedModel.load()

        #expect(unusedModel.canDelete)
        #expect(!cookedModel.canDelete)
        #expect(await unusedModel.deleteDish())
        #expect(try await dishes.find(id: unused.id) == nil)
    }

    /// 失敗しても画面の中身は残り、もう一度押せる。
    @Test func 削除に失敗したらやり直せる() async throws {
        let dishes = InMemoryDishRepository()
        let dish = Dish(name: try name("スープ"))
        try await dishes.save(dish)
        let viewModel = make(dishes: dishes, dishID: dish.id)
        await viewModel.load()
        dishes.setError(.persistenceFailed)

        #expect(await viewModel.deleteDish() == false)
        #expect(viewModel.deleteError != nil)
        #expect(viewModel.canDelete)

        dishes.setError(nil)
        #expect(await viewModel.deleteDish())
        #expect(viewModel.deleteError == nil)
    }
}
