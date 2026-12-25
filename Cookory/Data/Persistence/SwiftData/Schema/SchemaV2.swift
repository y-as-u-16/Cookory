import Foundation
import SwiftData

/// 料理に図鑑の番号を持たせた版。
enum SchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            MealRecordModel.self, DishModel.self, DishLogModel.self,
            PhotoAssetModel.self, RecipeModel.self, DishNumberCounterModel.self,
        ]
    }
}

enum CookoryMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self] }

    static var stages: [MigrationStage] { [addDishNumbers] }

    private static let addDishNumbers = MigrationStage.custom(
        fromVersion: SchemaV1.self,
        toVersion: SchemaV2.self,
        willMigrate: nil,
        didMigrate: { context in
            let dishes = try context.fetch(FetchDescriptor<DishModel>(
                sortBy: [SortDescriptor(\.createdAt), SortDescriptor(\.name)]
            ))
            for dish in dishes {
                dish.number = try context.issueDishNumber()
            }
            try context.save()
        }
    )
}
