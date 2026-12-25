import Foundation
import Testing
import UIKit
@testable import Cookory

/// 撮影の処理が終わる前に別のボタンを押しても、撮った写真が消えないこと (#127)。
@MainActor
struct CameraShotsTests {
    private let shots = CameraShots(limit: 3)

    private func photo(_ color: UIColor = .red) -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).jpegData(withCompressionQuality: 1) {
            color.setFill()
            $0.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
    }

    @Test func 撮る前は写真選びへ移れて_完了はできない() {
        #expect(shots.canChooseFromLibrary)
        #expect(shots.canCapture)
        #expect(!shots.canFinish)
    }

    @Test func 一枚目の処理中は写真選びへ移れない() async {
        await shots.capture {
            #expect(!shots.canChooseFromLibrary)
            #expect(!shots.canFinish)
            return photo()
        }

        #expect(shots.captured.count == 1)
        #expect(shots.canFinish)
        #expect(!shots.canChooseFromLibrary)
    }

    @Test func 二枚目の処理中は完了できず_確定すると二枚とも残る() async {
        let first = photo(.red), second = photo(.blue)
        await shots.capture { first }

        await shots.capture {
            #expect(!shots.canFinish)
            return second
        }

        #expect(shots.canFinish)
        #expect(shots.captured.map(\.data) == [first, second])
    }

    @Test func 処理中のシャッターは受け付けない() async {
        await shots.capture {
            #expect(!shots.canCapture)
            await shots.capture { photo(.blue) }
            return photo()
        }

        #expect(shots.captured.count == 1)
    }

    /// 撮影が中断されたときと、画像として読めないデータが届いたとき。
    @Test(arguments: [nil, Data([1])])
    func 一枚目に失敗しても撮り直しも写真選びもできる(result: Data?) async {
        await shots.capture { result }

        #expect(shots.captured.isEmpty)
        #expect(shots.canCapture)
        #expect(shots.canChooseFromLibrary)
    }

    @Test func 二枚目に失敗しても一枚目を保存できる() async {
        await shots.capture { photo() }
        await shots.capture { nil }

        #expect(shots.captured.count == 1)
        #expect(shots.canFinish)
        #expect(shots.canCapture)
    }

    @Test func 上限まで撮ると撮れず_取り消すとまた撮れる() async {
        for _ in 0..<3 { await shots.capture { photo() } }
        #expect(!shots.canCapture)
        #expect(shots.canFinish)

        shots.undoLast()

        #expect(shots.captured.count == 2)
        #expect(shots.canCapture)
    }
}
