import Foundation
import Observation

/// 閉じると失われる入力を持つ画面の状態。
@MainActor
protocol DiscardConfirming: AnyObject {
    /// 閉じる前に確認が要るか。
    var needsDiscardConfirmation: Bool { get }

    /// 「捨てる」が選ばれた。進行中の処理があれば止める。
    func didDiscard()
}

extension DiscardConfirming {
    func didDiscard() {}
}

/// NavigationStack の path を保持する。
///
/// @MainActor なのは SwiftUI の描画と同じ文脈で更新されるため。
@MainActor
@Observable
final class AppRouter {
    var path: [AppRoute] = [] {
        didSet { unsavedScreens.removeAll { $0.depth > path.count } }
    }

    /// 書きかけがある画面。
    @ObservationIgnored private var unsavedScreens: [UnsavedScreen] = []

    private var pendingDiscard: PendingDiscard?

    var isConfirmingDiscard: Bool { pendingDiscard != nil }

    /// タブごとに独立した Router を持つ。共有すると、あるタブで開いた
    /// 詳細画面が別のタブにも現れる。
    static func perTab() -> [AppTab: AppRouter] {
        Dictionary(uniqueKeysWithValues: AppTab.allCases.map { ($0, AppRouter()) })
    }

    init(path: [AppRoute] = []) {
        self.path = path
    }

    func push(_ route: AppRoute) {
        path.append(route)
    }

    /// 最前面の画面を差し替える。戻ったときに、済んだ画面へ帰らせない。
    func replaceTop(with route: AppRoute) {
        path = path.dropLast() + [route]
    }

    /// 写真を保存する画面へ進む。失敗した画面から選び直したときは、その画面を残さない。
    func showCapture(_ photos: CapturedPhotos) {
        if case .capture = path.last {
            replaceTop(with: .capture(photos))
        } else {
            push(.capture(photos))
        }
    }

    func pop() {
        guard !path.isEmpty else { return }
        path.removeLast()
    }

    func popToRoot() {
        path.removeAll()
    }

    /// 指定の Route まで戻る。見つからなければ何もしない。
    /// 存在しない Route を指定したときに全部消えると、意図しない画面に飛ぶため。
    func pop(to route: AppRoute) {
        guard let index = path.lastIndex(of: route) else { return }
        path.removeSubrange((index + 1)...)
    }
}

// MARK: - 書きかけの確認

extension AppRouter {
    private struct UnsavedScreen {
        let route: AppRoute

        /// この画面を含む path の長さ。これより短くなると画面が閉じる。
        let depth: Int
        let model: any DiscardConfirming

        /// 保存の完了が画面から届く前に閉じることがあるため、最新の状態も見る。
        func isClosed(byLength length: Int) -> Bool {
            depth > length && model.needsDiscardConfirmation
        }
    }

    private enum PendingDiscard {
        /// まだ画面は開いている。捨てるなら 1 つ戻る。
        case pop

        /// システムが先に画面を閉じた。編集を続けるなら開き直す。
        case reopen(path: [AppRoute], screens: [UnsavedScreen])
    }

    /// 書きかけの有無を画面から知らせる。入力できるのは最前面の画面だけなので、
    /// 知らせた時点の path の末尾がその画面になる。
    func updateUnsaved(_ model: any DiscardConfirming) {
        guard model.needsDiscardConfirmation else {
            unsavedScreens.removeAll { $0.model === model }
            return
        }
        // 開き直すと、奥の画面からも改めて知らされる。最初の深さのまま扱う。
        guard !unsavedScreens.contains(where: { $0.model === model }), let route = path.last else {
            return
        }
        unsavedScreens.append(UnsavedScreen(route: route, depth: path.count, model: model))
    }

    /// 書きかけが残っている画面の状態。開き直すときに入力を引き継ぐ。
    func unsavedModel<Model: DiscardConfirming>(for route: AppRoute) -> Model? {
        unsavedScreens.first { $0.route == route }?.model as? Model
    }

    /// 戻るボタンからの遷移。
    func requestPop() {
        if unsavedScreens.contains(where: { $0.isClosed(byLength: path.count - 1) }) {
            pendingDiscard = .pop
        } else {
            pop()
        }
    }

    /// NavigationStack に渡す path。Binding(get:set:) で渡すと、2 画面先から
    /// 戻ったときに画面の .task が動かず、古い内容が出たままになる。
    var stackPath: [AppRoute] {
        get { path }
        set { systemDidChangePath(to: newValue) }
    }

    /// NavigationStack から届く遷移。選択中のタブの押し直しなど、画面が
    /// 閉じた後に届くため拒めない。いったん受け入れ、必要なら開き直す。
    private func systemDidChangePath(to newPath: [AppRoute]) {
        let closed = unsavedScreens.filter { $0.isClosed(byLength: newPath.count) }
        let previousPath = path
        path = newPath
        if !closed.isEmpty {
            pendingDiscard = .reopen(path: previousPath, screens: closed)
        }
    }

    func confirmDiscard() {
        defer { pendingDiscard = nil }
        switch pendingDiscard {
        case .pop:
            let closed = unsavedScreens.filter { $0.isClosed(byLength: path.count - 1) }
            pop()
            closed.forEach { $0.model.didDiscard() }
        case .reopen(_, let screens):
            screens.forEach { $0.model.didDiscard() }
        case nil:
            break
        }
    }

    func cancelDiscard() {
        defer { pendingDiscard = nil }
        guard case .reopen(let previousPath, let screens) = pendingDiscard else { return }
        path = previousPath
        unsavedScreens.append(contentsOf: screens)
    }
}
