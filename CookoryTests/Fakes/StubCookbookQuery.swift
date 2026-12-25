import Foundation
@testable import Cookory

/// テスト用の CookbookQuery。ソートとページングは実装と同じ関数を使う。
@MainActor
final class StubCookbookQuery: CookbookQuery {
    private var allItems: [CookbookItem]
    private var errorToThrow: DomainError?

    /// 設定されている間、読み出しはここで待たされる。
    private var gate: AsyncGate?
    private(set) var isWaiting = false

    nonisolated init(items: [CookbookItem] = []) {
        allItems = items
    }

    func items(sort: CookbookSort, limit: Int, offset: Int) async throws -> [CookbookItem] {
        if let gate {
            isWaiting = true
            await gate.wait()
            isWaiting = false
        }
        if let errorToThrow { throw errorToThrow }
        return SwiftDataCookbookQuery.sorted(allItems, by: sort)
            .dropFirst(offset)
            .prefix(limit)
            .map { $0 }
    }

    func setItems(_ items: [CookbookItem]) {
        allItems = items
    }

    func setGate(_ gate: AsyncGate?) {
        self.gate = gate
    }

    func setError(_ error: DomainError?) {
        errorToThrow = error
    }
}
