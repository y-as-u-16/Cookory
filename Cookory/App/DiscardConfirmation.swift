import SwiftUI

extension View {
    /// 書きかけがある間、戻る操作に確認を挟む。
    func confirmsDiscardOnBack(_ isNeeded: Bool) -> some View {
        modifier(DiscardConfirmation(isNeeded: isNeeded))
    }
}

/// 標準の戻るボタンは押されたことを横取りできないため、書きかけがある間だけ
/// 隠して差し替える。隠すと端からのスワイプで戻る操作も止まる。
private struct DiscardConfirmation: ViewModifier {
    let isNeeded: Bool

    @State private var isConfirming = false
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(isNeeded)
            .toolbar {
                if isNeeded {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { isConfirming = true } label: {
                            Image(systemName: "chevron.backward")
                        }
                        .accessibilityLabel(Text(L10n.commonBack))
                    }
                }
            }
            .alert(Text(L10n.discardConfirmTitle), isPresented: $isConfirming) {
                Button(String(localized: L10n.discardConfirmKeepEditing), role: .cancel) {}
                Button(String(localized: L10n.discardConfirmDiscard), role: .destructive) {
                    dismiss()
                }
            } message: {
                Text(L10n.discardConfirmMessage)
            }
    }
}
