import Foundation
import Testing
@testable import Cookory

@MainActor
struct AppRouterTests {
    @Test func pushで遷移先が積まれる() {
        let router = AppRouter()
        let id = UUID()

        router.push(.mealDetail(id))

        #expect(router.path == [.mealDetail(id)])
    }

    @Test func popで1つ戻る() {
        let router = AppRouter(path: [.settings, .mealDetail(UUID())])

        router.pop()

        #expect(router.path == [.settings])
    }

    @Test func 最前面だけを差し替える() {
        let id = UUID()
        let router = AppRouter(path: [.settings, .capture(CapturedPhotos(source: .camera([]), day: nil))])

        router.replaceTop(with: .mealDetail(id))

        #expect(router.path == [.settings, .mealDetail(id)])
    }

    @Test func 写真が決まると保存の画面へ進む() {
        let photos = CapturedPhotos(source: .camera([]), day: nil)
        let router = AppRouter(path: [.settings])

        router.showCapture(photos)

        #expect(router.path == [.settings, .capture(photos)])
    }

    /// 失敗した画面が残ると、記録を終えて戻ったときにまた現れる。
    @Test func 選び直すと失敗した画面を差し替える() {
        let failed = CapturedPhotos(source: .camera([]), day: nil)
        let chosen = CapturedPhotos(source: .camera([]), day: nil)
        let router = AppRouter(path: [.settings, .capture(failed)])

        router.showCapture(chosen)

        #expect(router.path == [.settings, .capture(chosen)])
    }

    /// 戻る操作を連打してもクラッシュしない。
    @Test func 空の状態でpopしても安全() {
        let router = AppRouter()

        router.pop()

        #expect(router.path.isEmpty)
    }

    @Test func popToRootで全部戻る() {
        let router = AppRouter(path: [.settings, .dishDetail(UUID()), .mealDetail(UUID())])

        router.popToRoot()

        #expect(router.path.isEmpty)
    }

    @Test func 指定した画面まで戻る() {
        let dishID = UUID()
        let router = AppRouter(path: [.settings, .dishDetail(dishID), .mealDetail(UUID())])

        router.pop(to: .dishDetail(dishID))

        #expect(router.path == [.settings, .dishDetail(dishID)])
    }

    /// 存在しない Route で path が全消しになると、意図しない画面へ飛ぶ。
    @Test func 存在しない画面を指定しても何も起きない() {
        let original: [AppRoute] = [.settings, .mealDetail(UUID())]
        let router = AppRouter(path: original)

        router.pop(to: .dishDetail(UUID()))

        #expect(router.path == original)
    }

    @Test func 同じ画面が複数あるときは最後のものまで戻る() {
        let router = AppRouter(path: [.settings, .dishDetail(UUID()), .settings, .mealDetail(UUID())])

        router.pop(to: .settings)

        #expect(router.path.count == 3)
        #expect(router.path.last == .settings)
    }

    // MARK: - 書きかけの確認 (#94)

    private final class StubScreen: DiscardConfirming {
        var needsDiscardConfirmation = true
        private(set) var discardCount = 0
        func didDiscard() { discardCount += 1 }
    }

    private let meal = AppRoute.mealDetail(UUID())
    private let dish = AppRoute.dishDetail(UUID())

    @Test func 書きかけが無ければ確認せずに戻る() {
        let router = AppRouter(path: [meal])

        router.requestPop()

        #expect(router.path.isEmpty)
        #expect(!router.isConfirmingDiscard)
    }

    @Test func 書きかけがあると確認するまで戻らない() {
        let router = AppRouter(path: [meal])
        router.updateUnsaved(StubScreen())

        router.requestPop()
        #expect(router.path == [meal])
        #expect(router.isConfirmingDiscard)

        router.confirmDiscard()
        #expect(router.path.isEmpty)
        #expect(!router.isConfirmingDiscard)
    }

    @Test func 編集を続けると画面に留まり_次も確認する() {
        let router = AppRouter(path: [meal])
        router.updateUnsaved(StubScreen())
        router.requestPop()

        router.cancelDiscard()
        #expect(router.path == [meal])
        #expect(!router.isConfirmingDiscard)

        router.requestPop()
        #expect(router.isConfirmingDiscard)
    }

    @Test func 保存して書きかけが無くなれば確認しない() {
        let router = AppRouter(path: [meal])
        let screen = StubScreen()
        router.updateUnsaved(screen)
        screen.needsDiscardConfirmation = false
        router.updateUnsaved(screen)

        router.requestPop()

        #expect(router.path.isEmpty)
    }

    /// 画面からの知らせが遅れても、保存済みの画面で確認を出さない。
    @Test func 知らせが届く前に保存が済んでいれば確認しない() {
        let router = AppRouter(path: [meal])
        let screen = StubScreen()
        router.updateUnsaved(screen)
        screen.needsDiscardConfirmation = false

        router.stackPath = []

        #expect(!router.isConfirmingDiscard)
    }

    @Test func 知らせが届く前に保存が済んでいれば戻るボタンでも確認しない() {
        let router = AppRouter(path: [meal])
        let screen = StubScreen()
        router.updateUnsaved(screen)
        screen.needsDiscardConfirmation = false

        router.requestPop()

        #expect(router.path.isEmpty)
        #expect(!router.isConfirmingDiscard)
    }

    @Test func 上の画面を捨てても下の画面の書きかけは確認の対象に残る() {
        let router = AppRouter(path: [meal])
        router.updateUnsaved(StubScreen())
        router.push(dish)
        router.updateUnsaved(StubScreen())

        router.requestPop()
        router.confirmDiscard()
        #expect(router.path == [meal])

        router.requestPop()
        #expect(router.isConfirmingDiscard)
    }

    @Test func 書きかけの画面へ戻るだけなら確認しない() {
        let router = AppRouter(path: [meal])
        router.updateUnsaved(StubScreen())
        router.push(dish)

        router.stackPath = [meal]

        #expect(router.path == [meal])
        #expect(!router.isConfirmingDiscard)
    }

    /// タブの押し直しは、画面が閉じた後に空の path が届く。
    @Test func システムに閉じられても編集を続けると書きかけごと開き直す() {
        let router = AppRouter(path: [meal])
        let screen = StubScreen()
        router.updateUnsaved(screen)
        router.push(dish)

        router.stackPath = []
        #expect(router.path.isEmpty)
        #expect(router.isConfirmingDiscard)

        router.cancelDiscard()
        #expect(router.path == [meal, dish])
        let restored: StubScreen? = router.unsavedModel(for: meal)
        #expect(restored === screen)

        router.stackPath = []
        #expect(router.isConfirmingDiscard)
    }

    @Test func システムに閉じられて捨てると書きかけを引き継がない() {
        let router = AppRouter(path: [meal])
        router.updateUnsaved(StubScreen())
        router.stackPath = []

        router.confirmDiscard()
        router.push(meal)

        let restored: StubScreen? = router.unsavedModel(for: meal)
        #expect(restored == nil)
        #expect(!router.isConfirmingDiscard)
    }

    /// 隠れていた画面には、閉じたことが SwiftUI から届かない。
    @Test(arguments: [true, false])
    func 捨てたときだけ画面の状態へ知らせる(isClosedBySystem: Bool) {
        let router = AppRouter(path: [meal])
        let screen = StubScreen()
        router.updateUnsaved(screen)
        func close() { if isClosedBySystem { router.stackPath = [] } else { router.requestPop() } }

        close()
        router.cancelDiscard()
        #expect(screen.discardCount == 0)

        close()
        router.confirmDiscard()
        #expect(screen.discardCount == 1)
    }

    /// 戻るボタンの長押しでは、途中の画面まで一度に戻れる。
    @Test func システムに閉じられて捨てても余分には戻らない() {
        let router = AppRouter(path: [dish, meal])
        router.updateUnsaved(StubScreen())
        router.stackPath = [dish]

        router.confirmDiscard()

        #expect(router.path == [dish])
    }

    @Test func 重ねて知らされても最初の深さのまま扱う() {
        let router = AppRouter(path: [meal])
        let screen = StubScreen()
        router.updateUnsaved(screen)
        router.push(dish)
        router.updateUnsaved(screen)

        router.requestPop()

        #expect(router.path == [meal])
        #expect(!router.isConfirmingDiscard)
    }

    /// 閉じた画面の印が残ると、次に開いた画面で身に覚えのない確認が出る。
    @Test func 画面が閉じたら書きかけの印も消える() {
        let router = AppRouter(path: [meal])
        router.updateUnsaved(StubScreen())
        router.pop()

        router.push(dish)
        router.requestPop()

        #expect(router.path.isEmpty)
        #expect(!router.isConfirmingDiscard)
    }
}

struct AppRouteTests {
    /// NavigationStack の path に載せるには Hashable の一致が正しく効く必要がある。
    @Test func 同じIDのRouteは等しい() {
        let id = UUID()

        #expect(AppRoute.mealDetail(id) == AppRoute.mealDetail(id))
    }

    @Test func 種類が違えば等しくない() {
        let id = UUID()

        #expect(AppRoute.mealDetail(id) != AppRoute.dishDetail(id))
    }
}
