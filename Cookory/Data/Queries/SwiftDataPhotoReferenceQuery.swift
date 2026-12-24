import Foundation
import SwiftData

/// PhotoReferenceQuery の SwiftData 実装。
struct SwiftDataPhotoReferenceQuery: PhotoReferenceQuery {
    private let store: SwiftDataStore

    init(store: SwiftDataStore) {
        self.store = store
    }

    func referencedPhotoIDs() async throws -> Set<UUID> {
        try await withPersistenceError {
            try await store.perform { context in
                let mealPhotoIDs = try context.fetch(FetchDescriptor<MealRecordModel>())
                    .flatMap(\.photoIDs)
                let recipePhotoIDs = try context.fetch(FetchDescriptor<RecipeModel>())
                    .flatMap { try RecipeModel.decodeAllIDs($0.photoIDsJSON) }
                return Set(mealPhotoIDs).union(recipePhotoIDs)
            }
        }
    }
}
