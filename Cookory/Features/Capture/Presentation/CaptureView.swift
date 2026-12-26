import PhotosUI
import SwiftUI

/// 写真を選んで記録する画面。アプリで最も重要な画面（APP_DESIGN.md #8）。
///
/// 選択した時点で保存する。確認ボタンを挟まないのは
/// 「Record Now, Organize Later」の実装（APP_DESIGN.md #4.3）。
/// 開いたらすぐカメラ（無ければ写真選び）を出し、保存できたら入力画面へ進む。
/// この画面そのものが見えるのは、取り消したときと保存に失敗したとき。
struct CaptureView: View {
    /// 1 回の食卓で扱える枚数の上限。撮影と選択で揃える。
    /// 画像の保存が直列なため、多すぎると待ち時間が体感できるほど伸びる。
    static let photoLimit = 10

    @State private var viewModel: CaptureViewModel
    @State private var selection: [PhotosPickerItem] = []
    @State private var isShowingCamera = false
    @State private var isShowingLibrary = false
    @State private var opensLibraryAfterCamera = false
    @State private var hasOpenedPicker = false

    private let onSaved: (UUID) -> Void
    private let onSplitByDate: ([PhotosPickerItem]) -> Void

    init(
        viewModel: CaptureViewModel,
        onSaved: @escaping (UUID) -> Void,
        onSplitByDate: @escaping ([PhotosPickerItem]) -> Void
    ) {
        _viewModel = State(wrappedValue: viewModel)
        self.onSaved = onSaved
        self.onSplitByDate = onSplitByDate
    }

    var body: some View {
        VStack(spacing: 24) {
            content
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(Text(L10n.captureTitle))
        .onAppear(perform: openPickerOnce)
        .photosPicker(
            isPresented: $isShowingLibrary,
            selection: $selection,
            maxSelectionCount: Self.photoLimit,
            matching: .images,
            photoLibrary: .shared()
        )
        .onChange(of: selection) { _, items in
            guard !items.isEmpty else { return }
            Task {
                await viewModel.save(photos: items)
                // 読めずに戻ったとき、同じ写真を選び直しても反応するようにする。
                if viewModel.state == .idle { selection = [] }
            }
        }
        // 保存が終わったら入力画面へ送る。確認画面を挟むと
        // 「あとで書く」が既定になり、料理名が付かない記録が溜まる。
        .onChange(of: viewModel.savedRecord?.id) { _, id in
            guard let id else { return }
            selection = []
            viewModel.reset()
            onSaved(id)
        }
        .alert(
            Text(L10n.captureDatesTitle),
            isPresented: Binding(get: { viewModel.state == .choosingDates }, set: { _ in })
        ) {
            Button(String(localized: L10n.captureDatesSplit)) {
                let items = selection
                reset()
                onSplitByDate(items)
            }
            Button(String(localized: L10n.captureDatesTogether)) {
                Task { await viewModel.saveTogether() }
            }
            Button(String(localized: L10n.commonCancel), role: .cancel, action: reset)
        } message: {
            Text(L10n.captureDatesMessage)
        }
        .fullScreenCover(isPresented: $isShowingCamera, onDismiss: openLibraryIfRequested) {
            MultiPhotoCameraView(
                limit: Self.photoLimit,
                onFinish: { images in
                    isShowingCamera = false
                    guard !images.isEmpty else { return }
                    Task { await viewModel.save(images: images) }
                },
                onChooseFromLibrary: {
                    opensLibraryAfterCamera = true
                    isShowingCamera = false
                },
                onCancel: { isShowingCamera = false }
            )
            .ignoresSafeArea()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle, .saved, .choosingDates:
            picker
        case .saving:
            ProgressView { Text(L10n.captureSaving) }
        case .failed(let message):
            FailureView(
                message: message,
                onRetry: { Task { await viewModel.retry() } },
                onChooseAgain: reset
            )
        }
    }

    private var picker: some View {
        VStack(spacing: 12) {
            // シミュレータではカメラが無いため出さない。
            if CameraSession.isAvailable {
                Button {
                    isShowingCamera = true
                } label: {
                    Label(L10n.captureTakePhoto, systemImage: "camera.fill")
                        .appFont(.title3, weight: .semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                }
                .buttonStyle(.glassProminent)
                .tint(AppColor.prominentFill)
            }

            Button {
                isShowingLibrary = true
            } label: {
                Label(L10n.captureChoosePhoto, systemImage: "photo.on.rectangle.angled")
                    .appFont(.title3, weight: .semibold)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            }
            // カメラがあるときは撮影を主役にし、選択は控えめにする。
            .buttonStyle(.glass)

            Text(L10n.capturePhotoLimit(Self.photoLimit))
                .appFont(.caption1)
                .foregroundStyle(.secondary)
        }
    }

    /// 選ぶ画面を閉じて戻ったときに、また開かないようにする。
    private func openPickerOnce() {
        guard !hasOpenedPicker else { return }
        hasOpenedPicker = true
        if CameraSession.isAvailable {
            isShowingCamera = true
        } else {
            isShowingLibrary = true
        }
    }

    /// カメラが閉じきる前に開くと、写真選びが出ないことがある。
    private func openLibraryIfRequested() {
        guard opensLibraryAfterCamera else { return }
        opensLibraryAfterCamera = false
        isShowingLibrary = true
    }

    private func reset() {
        selection = []
        viewModel.reset()
    }
}
