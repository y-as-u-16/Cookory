import Foundation
import Testing
@testable import Cookory

@MainActor
struct DishSuggestionsTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func item(_ name: String, count: Int = 1, daysAgo: Int = 1) throws -> CookbookItem {
        CookbookItem(
            dish: Dish(name: try #require(DishName(name))),
            number: 1,
            cookCount: count,
            lastCookedAt: count > 0 ? now.addingTimeInterval(-Double(daysAgo) * 86_400) : nil,
            latestPhotoID: nil
        )
    }

    private func suggestions(_ items: [CookbookItem]) async throws -> DishSuggestions {
        try await GetDishSuggestionsUseCase(cookbookQuery: StubCookbookQuery(items: items)).execute()
    }

    private func names(_ items: [CookbookItem]) -> [String] { items.map(\.dish.name.value) }

    // MARK: - 打つ前

    @Test func 料理が0件なら候補も無い() async throws {
        let suggestions = try await suggestions([])

        #expect(suggestions.matching("", excluding: []).isEmpty)
        #expect(suggestions.matching("唐揚げ", excluding: []).isEmpty)
    }

    @Test func 打つ前は最近の料理のあとによく作る料理が並ぶ() async throws {
        let recent = try (1...6).map { try item("最近\($0)", daysAgo: $0) }
        let frequent = try item("定番", count: 9, daysAgo: 90)
        let suggestions = try await suggestions(recent + [frequent])

        let shown = names(suggestions.matching("", excluding: []))

        #expect(shown == ["最近1", "最近2", "最近3", "最近4", "定番", "最近5", "最近6"])
    }

    @Test func 記録の無い料理は打つ前には出ず打てば最後に出る() async throws {
        let suggestions = try await suggestions([
            try item("スープ", count: 0), try item("野菜スープ", count: 1),
        ])

        #expect(names(suggestions.matching("", excluding: [])) == ["野菜スープ"])
        #expect(names(suggestions.matching("スープ", excluding: [])) == ["野菜スープ", "スープ"])
    }

    @Test func 大量にあっても出すのは上限まで() async throws {
        let suggestions = try await suggestions(try (1...500).map { try item("料理\($0)", daysAgo: $0) })

        #expect(suggestions.matching("", excluding: []).count == DishSuggestions.limit)
        #expect(suggestions.matching("料理", excluding: []).count == DishSuggestions.limit)
        #expect(names(suggestions.matching("料理500", excluding: [])) == ["料理500"])
    }

    // MARK: - 絞り込み

    @Test(arguments: [
        ("からあげ", "カラアゲ"), ("カラアゲ", "からあげ"), ("ｶﾚｰ", "カレー"), ("かれー", "ｶﾚｰ"),
        ("ﾊﾞﾝﾊﾞｰｸﾞ", "ばんばーぐ"), ("ＢＬＴ", "blt サンド"), ("creme", "Crème Brûlée"),
        ("鶏の 唐揚げ", "鶏の唐揚げ"), ("鶏の　唐揚げ", "鶏の唐揚げ"),
    ])
    func 書き方が違っても見つかる(typed: String, saved: String) async throws {
        let suggestions = try await suggestions([try item(saved), try item("味噌汁")])

        #expect(names(suggestions.matching(typed, excluding: [])) == [saved])
    }

    /// 日本語入力の変換を確定する前は、漢字の料理名もかなで届く。
    @Test(arguments: [
        ("からあげ", "唐揚げ"), ("から", "鶏の唐揚げ"), ("ぎょう", "餃子"), ("ちゃーはん", "炒飯"),
        ("とうふ", "豆腐ハンバーグ"), ("ちゃーh", "炒飯"),
    ])
    func 漢字の料理名も読みで見つかる(typed: String, saved: String) async throws {
        let suggestions = try await suggestions([try item(saved), try item("ポテトサラダ")])

        #expect(names(suggestions.matching(typed, excluding: [])) == [saved])
    }

    @Test func 読みは語の途中からは見つけない() async throws {
        let suggestions = try await suggestions([try item("唐揚げ")])

        #expect(suggestions.matching("らあげ", excluding: []).isEmpty)
    }

    @Test func 前から一致するものを先に出す() async throws {
        let suggestions = try await suggestions([
            try item("鶏の唐揚げ", count: 9), try item("唐揚げ", count: 1),
        ])

        #expect(names(suggestions.matching("唐揚げ", excluding: [])) == ["唐揚げ", "鶏の唐揚げ"])
    }

    @Test func 空白だけの入力は打つ前と同じ() async throws {
        let suggestions = try await suggestions([try item("唐揚げ")])

        #expect(names(suggestions.matching(" 　", excluding: [])) == ["唐揚げ"])
    }

    @Test func 指定した料理は出さない() async throws {
        let karaage = try item("唐揚げ")
        let suggestions = try await suggestions([karaage, try item("鶏の唐揚げ")])

        #expect(names(suggestions.matching("唐揚げ", excluding: [karaage.dish.id])) == ["鶏の唐揚げ"])
        #expect(names(suggestions.matching("", excluding: [karaage.dish.id])) == ["鶏の唐揚げ"])
    }

    @Test func 上限の長さの名前も見つかる() async throws {
        let long = String(repeating: "唐揚げ弁当", count: DishName.maxLength / 5)
        let suggestions = try await suggestions([try item(long)])

        #expect(names(suggestions.matching("からあげ", excluding: [])) == [long])
    }
}
