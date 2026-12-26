import PhotosUI
import SwiftUI

/// 昔の写真をまとめて選び、撮影日ごとの記録にする画面。
///
/// 通常の記録と違い、保存する前に確かめる。一度に何件もでき、
/// あとから 1 件ずつ直すのは手間がかかるため。
struct PhotoImportView: View {
    /// 確かめきれる量に収める。続きは何度でも取り込める。
    static let selectionLimit = 100

    @State private var viewModel: PhotoImportViewModel
    @State private var selection: [PhotosPickerItem] = []
    @State private var isShowingLibrary = false
    @State private var hasStarted = false
    @Environment(AppRouter.self) private var router

    private let initialPhotos: [PhotosPickerItem]
    private let onSelectMeal: (UUID) -> Void
    private let onDone: () -> Void

    init(
        viewModel: PhotoImportViewModel,
        initialPhotos: [PhotosPickerItem],
        onSelectMeal: @escaping (UUID) -> Void,
        onDone: @escaping () -> Void
    ) {
        _viewModel = State(wrappedValue: viewModel)
        self.initialPhotos = initialPhotos
        self.onSelectMeal = onSelectMeal
        self.onDone = onDone
    }

    var body: some View {
        content
            .navigationTitle(Text(L10n.importTitle))
            .navigationBarTitleDisplayMode(.inline)
            .confirmsDiscardOnBack(viewModel)
            .photosPicker(
                isPresented: $isShowingLibrary,
                selection: $selection,
                maxSelectionCount: Self.selectionLimit,
                matching: .images,
                photoLibrary: .shared()
            )
            .onAppear(perform: startOnce)
            .onDisappear(perform: stopIfClosed)
            .onChange(of: selection) { _, items in
                guard !items.isEmpty else { return }
                selection = []
                Task { await viewModel.read(items) }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.phase {
        case .choosing:
            chooser
        case .reading(let done, let total):
            VStack(spacing: 20) {
                ProgressView(value: Double(done), total: Double(max(total, 1))) {
                    Text(L10n.importReading(done, total))
                }
                Button(String(localized: L10n.importStop), action: viewModel.stop)
                    .buttonStyle(.glass)
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .reviewing, .saving:
            review
        }
    }

    // MARK: - 選ぶ

    private var chooser: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "photo.stack")
                    .font(.system(size: 48))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(L10n.importIntro)
                    .appFont(.body)
                    .multilineTextAlignment(.center)
                notices
                Button { isShowingLibrary = true } label: {
                    Label(L10n.captureChoosePhoto, systemImage: "photo.on.rectangle.angled")
                        .appFont(.title3, weight: .semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .tint(AppColor.prominentFill)
                Text(L10n.capturePhotoLimit(Self.selectionLimit))
                    .appFont(.caption1)
                    .foregroundStyle(.secondary)
            }
            .padding(24)
        }
    }

    @ViewBuilder
    private var notices: some View {
        if viewModel.phase == .reviewing, viewModel.failedCount > 0 {
            InlineErrorView(message: L10n.importFailedCount(viewModel.failedCount))
        }
        if viewModel.alreadyRecordedCount > 0 {
            Text(L10n.importAlreadyRecorded(viewModel.alreadyRecordedCount))
                .appFont(.subheadline)
                .foregroundStyle(.secondary)
        }
        if viewModel.unreadableCount > 0 {
            InlineErrorView(message: L10n.importUnreadable(viewModel.unreadableCount))
        }
        if let message = viewModel.errorMessage {
            InlineErrorView(message: message)
        }
    }

    // MARK: - 確かめる

    private var review: some View {
        List {
            Section {
                Text(viewModel.isFinished ? L10n.importFinished : L10n.importReview)
                    .appFont(.subheadline)
                notices
            }
            ForEach(viewModel.groups) { group in
                PhotoImportGroupSection(
                    group: group,
                    date: Binding(
                        get: { group.occurredAt },
                        set: { viewModel.setDate($0, for: group.id) }
                    ),
                    isIncluded: Binding(
                        get: { group.isIncluded },
                        set: { viewModel.setIncluded($0, for: group.id) }
                    ),
                    isEditable: viewModel.phase == .reviewing,
                    onSelectMeal: onSelectMeal
                )
            }
        }
        .safeAreaInset(edge: .bottom) { actionBar }
    }

    private var actionBar: some View {
        Group {
            if case .saving(let done, let total) = viewModel.phase {
                HStack(spacing: 16) {
                    ProgressView(value: Double(done), total: Double(total)) {
                        Text(L10n.importSaving(done, total)).appFont(.footnote)
                    }
                    Button(String(localized: L10n.importStop), action: viewModel.stop)
                        .buttonStyle(.bordered)
                        .disabled(viewModel.isStopping)
                }
            } else if viewModel.isFinished {
                mainButton(L10n.commonDone, action: onDone)
            } else {
                mainButton(
                    viewModel.savedCount > 0
                        ? L10n.importResume(viewModel.remainingCount)
                        : L10n.importStart(viewModel.remainingCount)
                ) {
                    Task { await viewModel.save() }
                }
                .disabled(viewModel.remainingCount == 0)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private func mainButton(
        _ title: LocalizedStringResource, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .appFont(.title3, weight: .semibold)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
        .buttonStyle(.borderedProminent)
        .tint(AppColor.prominentFill)
    }

    // MARK: - 始まりと終わり

    private func startOnce() {
        guard !hasStarted else { return }
        hasStarted = true
        guard viewModel.phase == .choosing else { return }
        if initialPhotos.isEmpty {
            isShowingLibrary = true
        } else {
            Task { await viewModel.read(initialPhotos) }
        }
    }

    /// 別のタブや記録の詳細を見ている間と、捨てるかを尋ねている間は続ける。
    private func stopIfClosed() {
        guard !router.isConfirmingDiscard,
              !router.path.contains(.importPhotos(initialPhotos)) else { return }
        viewModel.stop()
    }
}
