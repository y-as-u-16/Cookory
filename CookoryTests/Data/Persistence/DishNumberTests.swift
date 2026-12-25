import Foundation
import Testing
@testable import Cookory

struct DishNumberTests {
    private let base = Date(timeIntervalSince1970: 1_700_000_000)

    private func make() throws -> (SwiftDataDishRepository, SwiftDataCookbookQuery) {
        let store = try SwiftDataStore.makeInMemory()
        return (SwiftDataDishRepository(store: store), SwiftDataCookbookQuery(store: store))
    }

    @discardableResult
    private func add(_ name: String, to dishes: SwiftDataDishRepository) async throws -> Dish {
        let dish = Dish(name: try #require(DishName(name)))
        try await dishes.save(dish)
        try await dishes.save(DishLog(dishID: dish.id, mealRecordID: UUID(), cookedAt: base))
        return dish
    }

    private func numbers(_ query: SwiftDataCookbookQuery) async throws -> [String: Int] {
        let items = try await query.items(sort: .name, limit: 50, offset: 0)
        return Dictionary(uniqueKeysWithValues: items.map { ($0.dish.name.value, $0.number) })
    }

    @Test func 登録した順に番号が付く() async throws {
        let (dishes, query) = try make()
        for name in ["唐揚げ", "カレー", "豚汁"] { try await add(name, to: dishes) }

        #expect(try await numbers(query) == ["唐揚げ": 1, "カレー": 2, "豚汁": 3])
    }

    @Test func 料理を消してもほかの番号は変わらない() async throws {
        let (dishes, query) = try make()
        try await add("唐揚げ", to: dishes)
        let curry = try await add("カレー", to: dishes)
        try await add("豚汁", to: dishes)

        try await dishes.delete(id: curry.id)

        #expect(try await numbers(query) == ["唐揚げ": 1, "豚汁": 3])
    }

    @Test func 最後の番号を消しても使い回さない() async throws {
        let (dishes, query) = try make()
        try await add("唐揚げ", to: dishes)
        let curry = try await add("カレー", to: dishes)
        try await dishes.delete(id: curry.id)

        try await add("豚汁", to: dishes)

        #expect(try await numbers(query) == ["唐揚げ": 1, "豚汁": 3])
    }

    @Test func 名前を変えても番号は変わらない() async throws {
        let (dishes, query) = try make()
        let dish = try await add("唐揚げ", to: dishes)
        try await add("カレー", to: dishes)

        try await dishes.save(dish.renamed(to: try #require(DishName("鶏の唐揚げ"))))

        #expect(try await numbers(query) == ["鶏の唐揚げ": 1, "カレー": 2])
    }
}

/// 1.0.3 までの端末のデータを、番号のある形へ引き継ぐ。
///
/// Fixtures の .store は 1.0.3 のアプリが書いたもの。テストの中で前の版の形を作ると、
/// 同じ名前のモデルが並行するテストと衝突して落ちる。
struct DishNumberMigrationTests {
    private final class BundleToken {}

    private let dishesInOrder = [
        "ぶり大根", "ハンバーグ", "豚汁", "キーマカレー",
        "だし巻き玉子", "鮭のホイル焼き", "肉じゃが", "鶏の唐揚げ",
    ]

    private func withOldStore(_ name: String, _ body: (URL) async throws -> Void) async throws {
        let fixture = try #require(
            Bundle(for: BundleToken.self).url(forResource: name, withExtension: "store")
        )
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("test.store")
        try FileManager.default.copyItem(at: fixture, to: url)
        try await body(url)
    }

    private func items(at url: URL) async throws -> [CookbookItem] {
        try await SwiftDataCookbookQuery(store: try SwiftDataStore.makePersistent(at: url))
            .items(sort: .name, limit: 50, offset: 0)
            .sorted { $0.number < $1.number }
    }

    @Test func 前の版の料理に登録順の番号が付き記録も残る() async throws {
        try await withOldStore("dishes-1.0.3") { url in
            let store = try SwiftDataStore.makePersistent(at: url)
            let items = try await SwiftDataCookbookQuery(store: store)
                .items(sort: .name, limit: 50, offset: 0)
                .sorted { $0.number < $1.number }

            #expect(items.map(\.number) == Array(1...8))
            #expect(items.map(\.dish.name.value) == dishesInOrder)
            #expect(items.map(\.cookCount).reduce(0, +) == 10)
            #expect(items.filter(\.dish.isFavorite).map(\.dish.name.value) == ["鶏の唐揚げ"])
            #expect(items.allSatisfy { $0.latestPhotoID != nil })
        }
    }

    @Test func 引き継いだあとの新しい料理は続きの番号になる() async throws {
        try await withOldStore("dishes-1.0.3") { url in
            let store = try SwiftDataStore.makePersistent(at: url)
            let new = Dish(name: try #require(DishName("カレーうどん")))

            try await SwiftDataDishRepository(store: store).save(new)

            let items = try await SwiftDataCookbookQuery(store: store)
                .items(sort: .name, limit: 50, offset: 0)
            #expect(items.first { $0.id == new.id }?.number == 9)
        }
    }

    @Test func 開き直しても番号は変わらない() async throws {
        try await withOldStore("dishes-1.0.3") { url in
            let first = try await items(at: url)
            let second = try await items(at: url)

            #expect(first == second)
            #expect(second.map(\.number) == Array(1...8))
        }
    }

    @Test func 料理のない前の版のデータも開ける() async throws {
        try await withOldStore("empty-1.0.3") { url in
            let items = try await items(at: url)
            #expect(items.isEmpty)
        }
    }
}
