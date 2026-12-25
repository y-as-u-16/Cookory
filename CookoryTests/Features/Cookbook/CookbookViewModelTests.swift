import Foundation
import Testing
@testable import Cookory

@MainActor
struct CookbookViewModelTests {
    private func item(_ name: String, count: Int = 1) throws -> CookbookItem {
        CookbookItem(
            dish: Dish(name: try #require(DishName(name))), number: 1,
            cookCount: count,
            lastCookedAt: Date(),
            latestPhotoID: nil
        )
    }

    @Test func 読み込むと一覧が入る() async throws {
        let query = StubCookbookQuery(items: [try item("唐揚げ"), try item("カレー")])
        let viewModel = CookbookViewModel(query: query)

        await viewModel.load()

        #expect(viewModel.items.count == 2)
    }

    @Test func 料理が無ければ空状態になる() async {
        let viewModel = CookbookViewModel(query: StubCookbookQuery())

        await viewModel.load()

        #expect(viewModel.isEmpty)
    }

    @Test func ソートを変えると並びが変わる() async throws {
        let query = StubCookbookQuery(items: [
            try item("Z", count: 1), try item("A", count: 5),
        ])
        let viewModel = CookbookViewModel(query: query)
        await viewModel.load()

        await viewModel.changeSort(to: .mostCooked)

        #expect(viewModel.items.map(\.dish.name.value) == ["A", "Z"])
        #expect(viewModel.sort == .mostCooked)
    }

    /// 同じソートを選び直したときに読み直さない。
    @Test func 同じソートなら何もしない() async throws {
        let query = StubCookbookQuery(items: [try item("唐揚げ")])
        let viewModel = CookbookViewModel(query: query)
        await viewModel.load()

        await viewModel.changeSort(to: viewModel.sort)

        #expect(viewModel.items.count == 1)
    }

    @Test func 満杯でなければ続きは無いと判断する() async throws {
        let query = StubCookbookQuery(items: [try item("唐揚げ")])
        let viewModel = CookbookViewModel(query: query)

        await viewModel.load()

        #expect(!viewModel.hasMore)
    }

    @Test func 満杯なら続きを読む() async throws {
        let items = try (0..<CookbookViewModel.pageSize + 10).map { try item("料理\($0)") }
        let query = StubCookbookQuery(items: items)
        let viewModel = CookbookViewModel(query: query)
        await viewModel.load()
        #expect(viewModel.hasMore)

        await viewModel.loadMore()

        #expect(viewModel.items.count == items.count)
        #expect(!viewModel.hasMore)
    }

    /// 続きが無いのに読みに行くと同じ行が二重に並ぶ。
    @Test func 続きが無ければloadMoreは何もしない() async throws {
        let query = StubCookbookQuery(items: [try item("唐揚げ")])
        let viewModel = CookbookViewModel(query: query)
        await viewModel.load()

        await viewModel.loadMore()

        #expect(viewModel.items.count == 1)
    }

    @Test func 読み込みに失敗するとメッセージが入る() async {
        let query = StubCookbookQuery()
        await query.setError(.persistenceFailed)
        let viewModel = CookbookViewModel(query: query)

        await viewModel.load()

        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.errorMessage.map { !String(localized: $0).contains("DomainError") } == true)
    }

    private func items(_ count: Int) throws -> [CookbookItem] {
        try (0..<count).map { index in
            CookbookItem(
                dish: Dish(name: try #require(DishName("料理\(index)"))), number: 1,
                cookCount: 1,
                lastCookedAt: Date(timeIntervalSince1970: 1_700_000_000 - Double(index)),
                latestPhotoID: nil
            )
        }
    }

    /// 詳細から戻ったときに短くなると、見ていた位置が消えて上へ飛ばされる。
    @Test func 取り直しても読み込んだ件数を保つ() async throws {
        let all = try items(128)
        let query = StubCookbookQuery(items: all)
        let viewModel = CookbookViewModel(query: query)
        await viewModel.load()
        await viewModel.loadMore()
        #expect(viewModel.items.count == 100)

        await viewModel.reload()

        #expect(viewModel.items == Array(all.prefix(100)))
        #expect(viewModel.hasMore)
    }

    @Test func 最後まで読んだあとに取り直しても続きは無い() async throws {
        let all = try items(128)
        let query = StubCookbookQuery(items: all)
        let viewModel = CookbookViewModel(query: query)
        await viewModel.load()
        await viewModel.loadMore()
        await viewModel.loadMore()

        await viewModel.reload()

        #expect(viewModel.items == all)
        #expect(!viewModel.hasMore)
    }

    @Test func 取り直すと削除した料理が消える() async throws {
        let all = try items(128)
        let query = StubCookbookQuery(items: all)
        let viewModel = CookbookViewModel(query: query)
        await viewModel.load()
        await viewModel.loadMore()

        query.setItems(Array(all.dropFirst()))
        await viewModel.reload()

        #expect(viewModel.items == Array(all.dropFirst().prefix(100)))
    }

    @Test func 並べ替えると先頭のページから始まる() async throws {
        let query = StubCookbookQuery(items: try items(128))
        let viewModel = CookbookViewModel(query: query)
        await viewModel.load()
        await viewModel.loadMore()

        await viewModel.changeSort(to: .name)

        #expect(viewModel.items.count == CookbookViewModel.pageSize)
    }

    /// 続きを待つ間に取り直すと、あとから届いた続きが二重に並びかねない。
    @Test func 取り直しの前に始めた続きは捨てる() async throws {
        let all = try items(128)
        let query = StubCookbookQuery(items: all)
        let viewModel = CookbookViewModel(query: query)
        await viewModel.load()
        let gate = AsyncGate()
        query.setGate(gate)
        let more = Task { await viewModel.loadMore() }
        while !query.isWaiting { await Task.yield() }

        query.setGate(nil)
        await viewModel.reload()
        #expect(!viewModel.isLoading)
        await gate.open()
        await more.value

        #expect(viewModel.items == Array(all.prefix(50)))
        #expect(viewModel.hasMore)
        #expect(!viewModel.isLoading)
    }

    /// 続きだけが読めても、エラー表示の下に途中からの一覧が隠れる。
    @Test func 読み込みに失敗したら続きを読みに行かない() async throws {
        let query = StubCookbookQuery(items: try items(128))
        query.setError(.persistenceFailed)
        let viewModel = CookbookViewModel(query: query)
        await viewModel.load()

        query.setError(nil)
        await viewModel.loadMore()
        #expect(viewModel.items.isEmpty)

        await viewModel.reload()
        #expect(viewModel.items.count == CookbookViewModel.pageSize)
        #expect(viewModel.errorMessage == nil)
    }

    /// 並べ替えの直後に、前の並びの結果やエラーが遅れて届いても上書きしない。
    @Test(arguments: [nil, DomainError.persistenceFailed])
    func 並べ替えたら前の読み込みの結果は捨てる(lateError: DomainError?) async throws {
        let query = StubCookbookQuery(items: [try item("Z", count: 1), try item("A", count: 5)])
        let viewModel = CookbookViewModel(query: query)
        let gate = AsyncGate()
        query.setGate(gate)
        let old = Task { await viewModel.load() }
        while !query.isWaiting { await Task.yield() }

        query.setGate(nil)
        await viewModel.changeSort(to: .mostCooked)
        query.setItems([])
        query.setError(lateError)
        await gate.open()
        await old.value

        #expect(viewModel.items.map(\.dish.name.value) == ["A", "Z"])
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 取り直したあとに届いた続きのエラーは出さない() async throws {
        let query = StubCookbookQuery(items: try items(128))
        let viewModel = CookbookViewModel(query: query)
        await viewModel.load()
        let gate = AsyncGate()
        query.setGate(gate)
        let more = Task { await viewModel.loadMore() }
        while !query.isWaiting { await Task.yield() }

        query.setGate(nil)
        await viewModel.reload()
        query.setError(.persistenceFailed)
        await gate.open()
        await more.value

        #expect(viewModel.errorMessage == nil)
    }
}
