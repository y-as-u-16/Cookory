import Foundation
import Observation

@MainActor
@Observable
final class SearchViewModel {
    /// 入力が落ち着くまで待つ時間。タイプするたびにクエリを投げると
    /// 件数が増えたとき重くなる。
    static let debounceInterval: Duration = .milliseconds(300)
    static let resultLimit = 50
    static let recentLimit = 10

    private(set) var results: SearchResults = .empty

    /// 文字を打つ前に見せる、最近作った料理。
    private(set) var recentDishes: [CookbookItem] = []
    private(set) var hasLoadedRecent = false
    private(set) var isSearching = false
    private(set) var errorMessage: LocalizedStringResource?

    var keyword: String = ""

    private let query: SearchQuery
    private let cookbookQuery: CookbookQuery
    private let debounce: Duration
    private var searchTask: Task<Void, Never>?

    init(
        query: SearchQuery,
        cookbookQuery: CookbookQuery,
        debounce: Duration = SearchViewModel.debounceInterval
    ) {
        self.query = query
        self.cookbookQuery = cookbookQuery
        self.debounce = debounce
    }

    /// まだ何も打っていないか。
    var isKeywordEmpty: Bool { keyword.normalizedOrNil == nil }

    /// 入力が空でないのに結果が無い状態。案内を出し分けるために使う。
    var hasNoMatch: Bool {
        !isKeywordEmpty
            && results.isEmpty && !isSearching && errorMessage == nil
    }

    /// 最近作った料理を読む。打つ前の手がかりなので、読めなくても検索は使える。
    func loadRecent() async {
        do {
            recentDishes = try await cookbookQuery
                .items(sort: .recentlyCooked, limit: Self.recentLimit, offset: 0)
                .filter { $0.cookCount > 0 }
        } catch {
            recentDishes = []
        }
        hasLoadedRecent = true
    }

    /// 詳細画面で料理や記録を消して戻ったとき、消したものを残さない。
    func refresh() async {
        await loadRecent()
        if !isKeywordEmpty { await search() }
    }

    /// 入力の変化を受けてデバウンス付きで検索する。
    func keywordChanged(to newKeyword: String) {
        keyword = newKeyword
        searchTask?.cancel()

        guard !newKeyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            results = .empty
            errorMessage = nil
            return
        }

        searchTask = Task { [debounce] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
            await search()
        }
    }

    /// デバウンスを挟まず即座に検索する。
    func search() async {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = .empty
            return
        }

        isSearching = true
        defer { isSearching = false }

        do {
            results = try await query.search(keyword: trimmed, limit: Self.resultLimit)
            errorMessage = nil
        } catch {
            results = .empty
            errorMessage = L10n.errorGeneric
        }
    }

    func clear() {
        searchTask?.cancel()
        keyword = ""
        results = .empty
        errorMessage = nil
    }
}
