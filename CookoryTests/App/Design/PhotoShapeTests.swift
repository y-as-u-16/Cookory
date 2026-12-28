import SwiftUI
import Testing
@testable import Cookory

struct PhotoShapeTests {
    @Test(arguments: [(32, 6), (100, 14), (230, 20), (400, 20)])
    func 角の丸みは写真の大きさに合わせる(side: CGFloat, radius: CGFloat) {
        #expect(abs(CornerRadius.photo(side: side) - radius) < 0.001)
    }

    @Test(arguments: [
        CGSize(width: 104, height: 104), CGSize(width: 245, height: 326), CGSize(width: 326, height: 245),
    ])
    func 縦横の形を変えずに角だけを丸める(size: CGSize) {
        let rect = CGRect(origin: .zero, size: size)
        let path = PhotoShape().path(in: rect)

        #expect(path.boundingRect == rect)
        #expect(!path.contains(CGPoint(x: 1, y: 1)))
        // 丸く切ると、この位置は外になる。
        #expect(path.contains(CGPoint(x: size.width * 0.1, y: size.height * 0.1)))
    }

    @Test func 極端に細長い写真でも上下の端まで見える() {
        let path = PhotoShape().path(in: CGRect(x: 0, y: 0, width: 16, height: 326))

        #expect(path.contains(CGPoint(x: 8, y: 1)))
        #expect(path.contains(CGPoint(x: 1, y: 12)))
    }
}
