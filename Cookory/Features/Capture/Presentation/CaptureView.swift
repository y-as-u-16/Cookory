import PhotosUI
import SwiftUI

/// 撮ったか選んだかした写真を保存する画面。
///
/// 開いた時点で保存を始める。確認ボタンを挟まないのは
/// 「Record Now, Organize Later」の実装（APP_DESIGN.md #4.3）。
/// 保存できたらすぐ入力画面へ進むため、留まるのは失敗したときと、
/// 撮影日の違う写真の分け方を選ぶとき。
struct CaptureView: View {
    @State private var viewModel: CaptureViewModel
    @State private var hasStarted = false

    private let photos: CapturedPhotos
    private let onSaved: (UUID) -> Void
    private let onSplitByDate: ([PhotosPickerItem]) -> Void
    private let onChooseAgain: () -> Void
    private let onCancel: () -> Void

    init(
        viewModel: CaptureViewModel,
        photos: CapturedPhotos,
        onSaved: @escaping (UUID) -> Void,
        onSplitByDate: @escaping ([PhotosPickerItem]) -> Void,
        onChooseAgain: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        _viewModel = State(wrappedValue: viewModel)
        self.photos = photos
        self.onSaved = onSaved
        self.onSplitByDate = onSplitByDate
        self.onChooseAgain = onChooseAgain
        self.onCancel = onCancel
    }

    var body: some View {
        content
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(Text(L10n.captureTitle))
            .onAppear(perform: saveOnce)
            // 保存が終わったら入力画面へ送る。確認画面を挟むと
            // 「あとで書く」が既定になり、料理名が付かない記録が溜まる。
            .onChange(of: viewModel.savedRecord?.id) { _, id in
                if let id { onSaved(id) }
            }
            .alert(
                Text(L10n.captureDatesTitle),
                isPresented: Binding(get: { viewModel.state == .choosingDates }, set: { _ in })
            ) {
                Button(String(localized: L10n.captureDatesSplit), action: splitByDate)
                Button(String(localized: L10n.captureDatesTogether)) {
                    Task { await viewModel.saveTogether() }
                }
                Button(String(localized: L10n.commonCancel), role: .cancel) {
                    viewModel.cancelDateChoice()
                    onCancel()
                }
            } message: {
                Text(L10n.captureDatesMessage)
            }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle, .choosingDates:
            Color.clear
        case .saving, .saved:
            ProgressView { Text(L10n.captureSaving) }
        case .failed(let message):
            FailureView(
                message: message,
                onRetry: { Task { await viewModel.retry() } },
                onChooseAgain: onChooseAgain
            )
        }
    }

    /// タブを切り替えて戻ったときに、もう一度保存しないようにする。
    private func saveOnce() {
        guard !hasStarted else { return }
        hasStarted = true
        Task {
            switch photos.source {
            case .camera(let images): await viewModel.save(images: images)
            case .library(let items): await viewModel.save(photos: items)
            }
        }
    }

    private func splitByDate() {
        guard case .library(let items) = photos.source else { return }
        viewModel.cancelDateChoice()
        onSplitByDate(items)
    }
}
