import Foundation
import Observation

@MainActor
@Observable
final class CookbookViewModel {
    /// 1 度に読む件数。料理は年単位で増え続けるため全件を載せない。
    static let pageSize = 50

    private(set) var items: [CookbookItem] = []
    /// 先頭からの読み込み中か。
    private(set) var isReloading = false
    private var isLoadingMore = false
    private(set) var hasMore = true
    private(set) var errorMessage: LocalizedStringResource?

    var sort: CookbookSort = .recentlyCooked

    /// 読み直すたびに進む。古い読み込みの結果を見分けるために使う。
    @ObservationIgnored private var generation = 0

    private let query: CookbookQuery

    init(query: CookbookQuery) {
        self.query = query
    }

    var isLoading: Bool { isReloading || isLoadingMore }

    var isEmpty: Bool { items.isEmpty && !isLoading && errorMessage == nil }

    /// 先頭の 1 ページだけを読む。
    func load() async {
        await load(limit: Self.pageSize)
    }

    /// 読み込んだ件数を保ったまま取り直す。
    ///
    /// 1 ページに戻すと、下のほうを見ていたとき一覧が短くなり上へ飛ばされる。
    func reload() async {
        // 端数のまま読むと、満杯かどうかで続きの有無を判断できない。
        let pages = (items.count + Self.pageSize - 1) / Self.pageSize
        await load(limit: max(pages, 1) * Self.pageSize)
    }

    private func load(limit: Int) async {
        generation += 1
        let current = generation
        isReloading = true
        isLoadingMore = false

        do {
            let loaded = try await query.items(sort: sort, limit: limit, offset: 0)
            guard current == generation else { return }
            items = loaded
            hasMore = loaded.count == limit
            errorMessage = nil
        } catch {
            guard current == generation else { return }
            items = []
            errorMessage = L10n.errorLoad
        }
        isReloading = false
    }

    func loadMore() async {
        guard hasMore, !isLoading, errorMessage == nil else { return }
        let current = generation
        isLoadingMore = true

        do {
            let next = try await query.items(
                sort: sort, limit: Self.pageSize, offset: items.count
            )
            guard current == generation else { return }
            items.append(contentsOf: next)
            hasMore = next.count == Self.pageSize
        } catch {
            guard current == generation else { return }
            errorMessage = L10n.errorLoad
        }
        isLoadingMore = false
    }

    func changeSort(to newSort: CookbookSort) async {
        guard newSort != sort else { return }
        sort = newSort
        await load()
    }
}
