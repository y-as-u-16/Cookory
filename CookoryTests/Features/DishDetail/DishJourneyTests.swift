import CoreGraphics
import Testing
@testable import Cookory

struct DishJourneyTests {
    private func sizes(total: Int) -> [CGFloat] {
        (1...total).map { DishJourneyView.photoSize(ordinal: $0, total: total) }
    }

    @Test func 回を重ねるほど写真が大きくなる() {
        #expect(sizes(total: 3) == [68, 86, 104])
    }

    @Test func 一回だけなら大きく出す() {
        #expect(sizes(total: 1) == [104])
    }

    @Test func 数十回でも大きさの範囲に収まる() {
        let sizes = sizes(total: 60)

        #expect(sizes.first == 68)
        #expect(sizes.last == 104)
        #expect(zip(sizes, sizes.dropFirst()).allSatisfy { $0 < $1 })
    }
}
