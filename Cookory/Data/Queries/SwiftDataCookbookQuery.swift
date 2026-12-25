import Foundation
import SwiftData

/// CookbookQuery の SwiftData 実装。
struct SwiftDataCookbookQuery: CookbookQuery {
    private let store: SwiftDataStore

    init(store: SwiftDataStore) {
        self.store = store
    }

    func items(sort: CookbookSort, limit: Int, offset: Int) async throws -> [CookbookItem] {
        guard limit > 0 else { return [] }

        let items = try await withPersistenceError {
            try await store.perform { context -> [CookbookItem] in
                // 1 件ずつ fetchLogs を呼ぶと料理の数だけクエリが飛ぶ。
                // 全件を 1 度読んで畳む。
                let logs = try context.fetch(FetchDescriptor<DishLogModel>(
                    sortBy: [SortDescriptor(\.cookedAt, order: .reverse)]
                ))

                var logsByDish: [UUID: [DishLogModel]] = [:]
                for log in logs {
                    logsByDish[log.dishID, default: []].append(log)
                }

                let dishes = try context.fetch(FetchDescriptor<DishModel>())

                let photoByDish = try context.latestPhotoIDs(for: logsByDish)

                return try dishes.map { model in
                    let dishLogs = logsByDish[model.id] ?? []
                    return CookbookItem(
                        dish: try model.toDomain(),
                        number: model.number,
                        cookCount: dishLogs.count,
                        lastCookedAt: dishLogs.first?.cookedAt,
                        latestPhotoID: photoByDish[model.id]
                    )
                }
            }
        }

        // 並べ替えとページングを DB に任せられない。cookCount と lastCookedAt は
        // 履歴を畳んで初めて決まる派生値で、mostCooked などの順序はそれに依存する。
        return Self.sorted(items, by: sort)
            .dropFirst(offset)
            .prefix(limit)
            .map { $0 }
    }

    /// 記録のない料理は、どの並び順でも最後に置く。
    static func sorted(_ items: [CookbookItem], by sort: CookbookSort) -> [CookbookItem] {
        let uncooked = items.filter { $0.cookCount == 0 }.sorted { $0.number < $1.number }
        return sortedCooked(items.filter { $0.cookCount > 0 }, by: sort) + uncooked
    }

    private static func sortedCooked(
        _ items: [CookbookItem], by sort: CookbookSort
    ) -> [CookbookItem] {
        switch sort {
        case .recentlyCooked:
            return items.sorted { ($0.lastCookedAt ?? .distantPast) > ($1.lastCookedAt ?? .distantPast) }
        case .mostCooked:
            // 回数が同じなら名前順にする。並びが実行ごとに変わると探しにくい。
            return items.sorted {
                $0.cookCount == $1.cookCount
                    ? $0.dish.name.value < $1.dish.name.value
                    : $0.cookCount > $1.cookCount
            }
        case .notCookedRecently:
            return items.sorted { ($0.lastCookedAt ?? .distantPast) < ($1.lastCookedAt ?? .distantPast) }
        case .favorite:
            return items.sorted {
                $0.dish.isFavorite == $1.dish.isFavorite
                    ? $0.dish.name.value < $1.dish.name.value
                    : $0.dish.isFavorite
            }
        case .name:
            return items.sorted { $0.dish.name.value < $1.dish.name.value }
        }
    }
}
