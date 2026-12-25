import SwiftUI

extension View {
    /// 書きかけがある間、この画面を閉じる操作に確認を挟む。
    func confirmsDiscardOnBack(_ model: some DiscardConfirming) -> some View {
        modifier(DiscardGuard(model: model))
    }

    /// 書きかけを捨ててよいかを尋ねる。NavigationStack ごとに 1 つ付ける。
    func discardConfirmation(router: AppRouter) -> some View {
        modifier(DiscardConfirmation(router: router))
    }
}

/// 標準の戻るボタンは押されたことを横取りできないため、書きかけがある間だけ
/// 隠して差し替える。隠すと端からのスワイプで戻る操作も止まる。
private struct DiscardGuard<Model: DiscardConfirming>: ViewModifier {
    let model: Model

    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        let isNeeded = model.needsDiscardConfirmation
        content
            .navigationBarBackButtonHidden(isNeeded)
            .toolbar {
                if isNeeded {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { router.requestPop() } label: {
                            Image(systemName: "chevron.backward")
                        }
                        .accessibilityLabel(Text(L10n.commonBack))
                        .barItemTypeSize()
                    }
                }
            }
            .onChange(of: isNeeded, initial: true) {
                router.updateUnsaved(model)
            }
    }
}

private struct DiscardConfirmation: ViewModifier {
    let router: AppRouter

    func body(content: Content) -> some View {
        content.alert(
            Text(L10n.discardConfirmTitle),
            // 閉じる通知とボタンの処理は順序が保証されない。通知側でも状態を
            // 変えると「捨てる」が取り消しに化けるため、ボタンだけに任せる。
            isPresented: Binding(get: { router.isConfirmingDiscard }, set: { _ in })
        ) {
            Button(String(localized: L10n.discardConfirmKeepEditing), role: .cancel) {
                router.cancelDiscard()
            }
            Button(String(localized: L10n.discardConfirmDiscard), role: .destructive) {
                router.confirmDiscard()
            }
        } message: {
            Text(L10n.discardConfirmMessage)
        }
    }
}
