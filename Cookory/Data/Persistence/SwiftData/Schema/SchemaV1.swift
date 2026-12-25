import Foundation
import SwiftData

/// 初版のスキーマ。1.0.3 までの端末のデータがこの形をしている。
///
/// 最初からバージョンを切っておく。料理記録は年単位で残るデータで、
/// 移行が必要になってからバージョニングを導入すると既存データを救えない。
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            MealRecordModel.self, SchemaV1.DishModel.self, DishLogModel.self,
            PhotoAssetModel.self, RecipeModel.self,
        ]
    }

    /// 配信済みの形の写し。変えると、前の版のデータを見分けられず開けなくなる。
    @Model
    final class DishModel {
        #Index<DishModel>([\.name])

        @Attribute(.unique) var id: UUID
        var name: String
        var isFavorite: Bool
        var createdAt: Date
        var updatedAt: Date

        init(id: UUID, name: String, isFavorite: Bool, createdAt: Date, updatedAt: Date) {
            self.id = id
            self.name = name
            self.isFavorite = isFavorite
            self.createdAt = createdAt
            self.updatedAt = updatedAt
        }
    }
}
