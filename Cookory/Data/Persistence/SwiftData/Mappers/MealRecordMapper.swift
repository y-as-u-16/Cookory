import Foundation

extension MealRecordModel {
    func toDomain() -> MealRecord {
        MealRecord(
            id: id,
            occurredAt: occurredAt,
            mealType: mealTypeRawValue.flatMap(MealType.init(rawValue:)),
            note: note,
            photoIDs: photoIDs,
            dishLogIDs: dishLogIDs,
            libraryPhotoIDs: Self.decodeLibraryIDs(libraryPhotoIDsJSON),
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }

    func update(from meal: MealRecord) {
        occurredAt = meal.occurredAt
        mealTypeRawValue = meal.mealType?.rawValue
        note = meal.note
        photoIDs = meal.photoIDs
        dishLogIDs = meal.dishLogIDs
        libraryPhotoIDsJSON = Self.encodeLibraryIDs(meal.libraryPhotoIDs)
        updatedAt = meal.updatedAt
    }

    convenience init(from meal: MealRecord) {
        self.init(
            id: meal.id,
            occurredAt: meal.occurredAt,
            mealTypeRawValue: meal.mealType?.rawValue,
            note: meal.note,
            photoIDs: meal.photoIDs,
            dishLogIDs: meal.dishLogIDs,
            libraryPhotoIDsJSON: Self.encodeLibraryIDs(meal.libraryPhotoIDs),
            createdAt: meal.createdAt,
            updatedAt: meal.updatedAt
        )
    }

    /// 読めなくても記録は成り立つ。同じ写真を取り込めるようになるだけなので空にする。
    static func decodeLibraryIDs(_ json: String?) -> [String] {
        guard let json else { return [] }
        return (try? JSONDecoder().decode([String].self, from: Data(json.utf8))) ?? []
    }

    static func encodeLibraryIDs(_ ids: [String]) -> String? {
        guard !ids.isEmpty, let data = try? JSONEncoder().encode(ids) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
