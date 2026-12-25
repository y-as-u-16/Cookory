import Foundation
import SwiftData

extension ModelContext {
    /// 料理ごとに、最後に作ったときの写真を引く。図鑑と検索で同じ写真を出すために共有する。
    ///
    /// - Parameter logsByDish: 料理ごとの調理履歴。新しい順に並んでいること。
    func latestPhotoIDs(for logsByDish: [UUID: [DishLogModel]]) throws -> [UUID: UUID] {
        // 料理ごとに引くと件数ぶんクエリが飛ぶ。参照される記録だけをまとめて読む。
        let latestMealIDs = Set(logsByDish.values.compactMap(\.first?.mealRecordID))
        guard !latestMealIDs.isEmpty else { return [:] }
        let meals = try fetch(FetchDescriptor<MealRecordModel>(
            predicate: #Predicate { latestMealIDs.contains($0.id) }
        ))
        let photoByMeal = Dictionary(
            meals.map { ($0.id, $0.photoIDs.first) }, uniquingKeysWith: { first, _ in first }
        )
        return logsByDish.compactMapValues { logs in
            logs.first.flatMap { photoByMeal[$0.mealRecordID] ?? nil }
        }
    }
}
