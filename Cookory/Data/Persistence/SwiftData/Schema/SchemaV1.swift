import Foundation
import SwiftData

/// 項目を足すだけの変更は、ここに直接足して自動の移行に任せる。
/// 段階移行を入れると写しの無い版のデータが開けず、版を飛ばして更新した人の起動が止まる。
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            MealRecordModel.self, DishModel.self, DishLogModel.self,
            PhotoAssetModel.self, RecipeModel.self, DishNumberCounterModel.self,
        ]
    }
}

enum CookoryMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }

    static var stages: [MigrationStage] { [] }
}
