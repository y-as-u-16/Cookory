import SwiftUI

/// 同じ料理を作った履歴を時系列で見せる。本アプリの最重要の差別化画面。
struct DishDetailView: View {
    @State private var viewModel: DishDetailViewModel
    private let onOpenRecipe: () -> Void
    private let onDeleted: () -> Void
    @State private var isConfirmingDelete = false

    init(
        viewModel: DishDetailViewModel,
        onOpenRecipe: @escaping () -> Void,
        onDeleted: @escaping () -> Void
    ) {
        _viewModel = State(wrappedValue: viewModel)
        self.onOpenRecipe = onOpenRecipe
        self.onDeleted = onDeleted
    }

    var body: some View {
        ScrollView {
            content.padding()
        }
        .navigationTitle(viewModel.history?.dish.name.value ?? "")
        .navigationBarTitleDisplayMode(.inline)
        // 名前はカードに大きく出す。題名は戻るボタンの長押しと読み上げのために残す。
        .toolbar(removing: .title)
        .toolbar {
            shareButton
            favoriteButton
        }
        .sheet(
            isPresented: Binding(
                get: { viewModel.shareImage != nil },
                set: { if !$0 { viewModel.dismissShare() } }
            )
        ) {
            if let image = viewModel.shareImage {
                ShareSheetView(image: image)
            }
        }
        .alert(Text(L10n.dishDeleteConfirm), isPresented: $isConfirmingDelete) {
            Button(String(localized: L10n.commonCancel), role: .cancel) {}
            Button(String(localized: L10n.dishDelete), role: .destructive) {
                Task { if await viewModel.deleteDish() { onDeleted() } }
            }
        } message: {
            Text(L10n.dishDeleteMessage)
        }
        .task { await viewModel.load() }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            ProgressView().frame(maxWidth: .infinity)
        case .failed(let message):
            Text(message).foregroundStyle(.secondary)
        case .loaded(let history):
            VStack(alignment: .leading, spacing: 24) {
                DishSummaryView(history: history)
                Button(action: onOpenRecipe) {
                    Label(L10n.dishOpenRecipe, systemImage: "list.bullet.rectangle")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.glass)
                if !history.entries.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(L10n.dishJourney(history.cookCount))
                            .appFont(.title3, weight: .bold)
                            .accessibilityIdentifier("dishCookCount")
                        DishJourneyView(entries: history.entries)
                    }
                }
                if viewModel.canDelete { deleteSection }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var deleteSection: some View {
        VStack(spacing: 12) {
            Button(role: .destructive) {
                isConfirmingDelete = true
            } label: {
                Label(L10n.dishDelete, systemImage: "trash")
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.glass)
            if let error = viewModel.deleteError {
                InlineErrorView(message: error)
            }
        }
    }

    @ViewBuilder
    private var shareButton: some View {
        if viewModel.history != nil {
            Button {
                Task { await viewModel.prepareShare() }
            } label: {
                if viewModel.isPreparingShare {
                    ProgressView()
                } else {
                    Image(systemName: "square.and.arrow.up")
                }
            }
            .accessibilityLabel(Text(L10n.dishShare))
            .barItemTypeSize()
        }
    }

    @ViewBuilder
    private var favoriteButton: some View {
        if let history = viewModel.history {
            Button {
                Task { await viewModel.toggleFavorite() }
            } label: {
                Image(systemName: history.dish.isFavorite ? "heart.fill" : "heart")
                    .foregroundStyle(history.dish.isFavorite ? Color.accentColor : .secondary)
            }
            .accessibilityLabel(Text(history.dish.isFavorite ? L10n.dishRemoveFavorite : L10n.dishAddFavorite))
            .barItemTypeSize()
        }
    }
}

/// 共有シート。画像のプレビューを添えて渡す。
private struct ShareSheetView: View {
    let image: ShareImage

    var body: some View {
        VStack(spacing: 20) {
            if let uiImage = UIImage(data: image.data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 420)
                    .clipShape(RoundedRectangle(cornerRadius: CornerRadius.hero))
            }
            ShareLink(item: image, preview: SharePreview("Cookory")) {
                Label(L10n.dishShare, systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.glassProminent)
            .tint(AppColor.prominentFill)
        }
        .padding()
        .presentationDetents([.large])
    }
}
