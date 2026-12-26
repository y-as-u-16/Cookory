import Foundation

/// 前に付けた料理名の候補。打った文字で絞り込む。
nonisolated struct DishSuggestions: Equatable, Sendable {
    /// 一度に出す件数。探すより打つ方が早くなる数は出さない。
    static let limit = 10
    private static let recentCount = 4
    private static let frequentCount = 3

    private struct Candidate: Equatable, Sendable {
        let item: CookbookItem
        let key: String
        let readings: [String]

        func starts(with typed: String, reading: String?) -> Bool {
            if key.hasPrefix(typed) { return true }
            guard let reading, let whole = readings.first else { return false }
            return whole.hasPrefix(reading)
        }

        func contains(_ typed: String, reading: String?) -> Bool {
            if key.contains(typed) { return true }
            guard let reading else { return false }
            return readings.contains { $0.hasPrefix(reading) }
        }
    }

    static let empty = DishSuggestions(recentFirst: [])

    private let recent: [Candidate]
    private let frequent: [CookbookItem]

    init(recentFirst items: [CookbookItem]) {
        recent = items.map {
            Candidate(
                item: $0,
                key: DishNameKey.key(for: $0.dish.name.value),
                readings: DishNameKey.readings(of: $0.dish.name.value)
            )
        }
        frequent = Self.mostCookedFirst(items.filter { $0.cookCount > 1 })
    }

    func matching(_ text: String, excluding dishIDs: Set<UUID>) -> [CookbookItem] {
        let typed = DishNameKey.key(for: text)
        return typed.isEmpty
            ? beforeTyping(excluding: dishIDs)
            : matches(typed: typed, reading: DishNameKey.typedReading(text), excluding: dishIDs)
    }

    /// 最近の料理、よく作る料理、残りの順。
    private func beforeTyping(excluding dishIDs: Set<UUID>) -> [CookbookItem] {
        let cooked = recent.lazy.map(\.item).filter { $0.cookCount > 0 && !dishIDs.contains($0.id) }
        let leading = Array(cooked.prefix(Self.recentCount))
        var shown = Set(leading.map(\.id))
        let regulars = Array(
            frequent.lazy
                .filter { !dishIDs.contains($0.id) && !shown.contains($0.id) }
                .prefix(Self.frequentCount)
        )
        shown.formUnion(regulars.map(\.id))
        let rest = cooked.filter { !shown.contains($0.id) }
            .prefix(Self.limit - leading.count - regulars.count)
        return leading + regulars + rest
    }

    private func matches(
        typed: String, reading: String?, excluding dishIDs: Set<UUID>
    ) -> [CookbookItem] {
        var fromStart: [CookbookItem] = []
        var fromMiddle: [CookbookItem] = []
        for candidate in recent where !dishIDs.contains(candidate.item.id) {
            if candidate.starts(with: typed, reading: reading) {
                fromStart.append(candidate.item)
            } else if candidate.contains(typed, reading: reading) {
                fromMiddle.append(candidate.item)
            }
        }
        let ordered = Self.mostCookedFirst(fromStart) + Self.mostCookedFirst(fromMiddle)
        let cooked = ordered.filter { $0.cookCount > 0 }
        let uncooked = ordered.filter { $0.cookCount == 0 }
        return Array((cooked + uncooked).prefix(Self.limit))
    }

    /// 同じ回数なら、渡された順（最近のものが先）を保つ。
    private static func mostCookedFirst(_ items: [CookbookItem]) -> [CookbookItem] {
        items.enumerated()
            .sorted { ($1.element.cookCount, $0.offset) < ($0.element.cookCount, $1.offset) }
            .map(\.element)
    }
}
