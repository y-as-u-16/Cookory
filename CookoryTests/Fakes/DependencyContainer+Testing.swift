import Foundation
@testable import Cookory

extension DependencyContainer {
    /// 実際の画面と同じ組み立て。候補の読み込みだけは差し替えられる。
    @MainActor
    func makeMealDetailViewModel(
        mealID: UUID, cookbookQuery: CookbookQuery? = nil
    ) -> MealDetailViewModel {
        MealDetailViewModel(
            mealID: mealID,
            getMealDetail: getMealDetail,
            getDishSuggestions: GetDishSuggestionsUseCase(
                cookbookQuery: cookbookQuery ?? self.cookbookQuery
            ),
            updateMealRecord: updateMealRecord,
            assignDishToMeal: assignDishToMeal,
            deleteMealRecord: deleteMealRecord,
            editRecipe: editRecipe,
            removeDishFromMeal: removeDishFromMeal
        )
    }
}
