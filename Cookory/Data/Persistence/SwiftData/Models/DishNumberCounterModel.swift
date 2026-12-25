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
    /// 番号の無かった版から引き継いだ料理に、登録順で番号を配る。
    ///
    /// 開くたびに呼ぶ。途中で終了しても、次に開いたとき残りから配り直せる。
    func numberUnnumberedDishes() throws {
        let dishes = try fetch(FetchDescriptor<DishModel>(
            predicate: #Predicate { $0.number == 0 },
            sortBy: [SortDescriptor(\.createdAt), SortDescriptor(\.name)]
        ))
        guard !dishes.isEmpty else { return }
        for dish in dishes {
            dish.number = try issueDishNumber()
        }
        try save()
    }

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
