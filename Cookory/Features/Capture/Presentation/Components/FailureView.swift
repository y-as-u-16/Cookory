import SwiftUI

struct FailureView: View {
    let message: LocalizedStringResource
    let onRetry: () -> Void
    let onChooseAgain: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(L10n.captureFailedTitle, systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button(String(localized: L10n.captureRetry), action: onRetry)
                .buttonStyle(.borderedProminent)
                .tint(AppColor.prominentFill)
            Button(String(localized: L10n.captureChooseAgain), action: onChooseAgain)
        }
    }
}
