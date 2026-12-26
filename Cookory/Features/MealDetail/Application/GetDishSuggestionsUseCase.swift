import Foundation

/// 料理名の入力を助ける、前に付けた名前の候補を集める。
struct GetDishSuggestionsUseCase: Sendable {
    private let cookbookQuery: CookbookQuery

    init(cookbookQuery: CookbookQuery) {
        self.cookbookQuery = cookbookQuery
    }

    func execute() async throws -> DishSuggestions {
        let items = try await cookbookQuery.items(sort: .recentlyCooked, limit: .max, offset: 0)
        // 漢字の読みを調べるのに時間がかかる。料理が増えても画面を止めない。
        return await Task.detached { DishSuggestions(recentFirst: items) }.value
    }
}
