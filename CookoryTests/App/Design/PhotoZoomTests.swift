import CoreGraphics
import Testing
@testable import Cookory

struct PhotoZoomTests {
    private let container = CGSize(width: 400, height: 800)
    private let landscape = CGSize(width: 400, height: 300)

    private func magnified(_ zoom: PhotoZoom, by factor: CGFloat, around point: CGPoint = .zero) -> PhotoZoom {
        zoom.magnified(by: factor, around: point, photo: landscape, in: container)
    }

    @Test func 元の大きさより小さくも上限より大きくもならない() {
        #expect(magnified(PhotoZoom(), by: 0.2).scale == 1)
        #expect(magnified(PhotoZoom(), by: 100).scale == PhotoZoom.maximumScale)
    }

    @Test func 続けて広げると前の大きさから続く() {
        #expect(magnified(magnified(PhotoZoom(), by: 2), by: 1.5).scale == 3)
    }

    @Test func 指の下の場所を動かさずに広げる() {
        let zoom = magnified(PhotoZoom(), by: 2, around: CGPoint(x: 100, y: 0))

        #expect(zoom.offset == CGSize(width: -100, height: 0))
    }

    @Test func 動かしたあとでも指の下の場所を動かさずに広げる() {
        let tall = CGSize(width: 400, height: 800)
        let moved = PhotoZoom()
            .magnified(by: 2, around: .zero, photo: tall, in: container)
            .moved(by: CGSize(width: 40, height: -60), photo: tall, in: container)

        let zoom = moved.magnified(by: 1.5, around: CGPoint(x: 100, y: 50), photo: tall, in: container)

        #expect(zoom.offset == CGSize(width: 10, height: -115))
    }

    @Test func 上限で止まったときは実際に広がったぶんだけ寄せる() {
        let zoom = magnified(magnified(PhotoZoom(), by: 4), by: 2, around: CGPoint(x: 100, y: 0))

        #expect(zoom.scale == PhotoZoom.maximumScale)
        #expect(zoom.offset == CGSize(width: -25, height: 0))
    }

    @Test func 広げる前は動かせない() {
        let zoom = PhotoZoom().moved(
            by: CGSize(width: 50, height: 50), photo: landscape, in: container
        )

        #expect(zoom == PhotoZoom())
    }

    @Test func 写真の端より先へは動かせない() {
        let zoom = magnified(PhotoZoom(), by: 2).moved(
            by: CGSize(width: 9999, height: 9999), photo: landscape, in: container
        )

        // 2 倍でも高さは 600 で、画面の 800 に収まっている。縦へは動かさない。
        #expect(zoom.offset == CGSize(width: 200, height: 0))
    }

    @Test func 元の大きさへ戻すと中央に戻る() {
        let moved = magnified(PhotoZoom(), by: 4, around: CGPoint(x: 150, y: 100))

        #expect(magnified(moved, by: 0.1) == PhotoZoom())
    }

    @Test func 二度押しで広げもう一度で戻す() {
        let zoom = PhotoZoom().toggled(around: CGPoint(x: 100, y: 0), photo: landscape, in: container)

        #expect(zoom.scale == PhotoZoom.doubleTapScale)
        #expect(zoom.toggled(around: .zero, photo: landscape, in: container) == PhotoZoom())
    }

    @Test(arguments: [CGFloat.nan, .infinity, 0, -1])
    func 計算できない倍率は無視する(factor: CGFloat) {
        let zoom = magnified(PhotoZoom(), by: 2)

        #expect(magnified(zoom, by: factor) == zoom)
    }
}
