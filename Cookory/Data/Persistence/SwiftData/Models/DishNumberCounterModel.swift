import Foundation
import SwiftData

/// 最後に配った図鑑の番号。1 件だけ持つ。
///
/// 残っている料理の最大値から決めると、最後の料理を消したとき番号を使い回してしまう。
@Model
final class DishNumberCounterModel {
    var lastNumber: Int

    init(lastNumber: Int) {
        self.lastNumber = lastNumber
    }
}

extension ModelContext {
    func issueDishNumber() throws -> Int {
        let counter: DishNumberCounterModel
        if let existing = try fetchOne(FetchDescriptor<DishNumberCounterModel>()) {
            counter = existing
        } else {
            counter = DishNumberCounterModel(lastNumber: 0)
            insert(counter)
        }
        counter.lastNumber += 1
        return counter.lastNumber
    }
}
