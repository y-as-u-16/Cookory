import SwiftUI

/// 1 件の食事記録。写真・料理名・レシピ・メモをこの 1 画面で書き切る。
///
/// 記録直後にそのまま開く画面でもある。料理名とレシピを別画面に分けると
/// 「あとで書こう」が積み上がるため、入力欄はすべてここに集める。
struct MealDetailView: View {
    @State private var viewModel: MealDetailViewModel
    @State private var isConfirmingDelete = false
    @FocusState private var isEditingText: Bool
    @FocusState private var isAddingDish: Bool

    private let onSelectDish: (UUID) -> Void
    private let onDeleted: () -> Void
    private static let addDishRowID = "addDishRow"

    init(
        viewModel: MealDetailViewModel,
        onSelectDish: @escaping (UUID) -> Void,
        onDeleted: @escaping () -> Void
    ) {
        _viewModel = State(wrappedValue: viewModel)
        self.onSelectDish = onSelectDish
        self.onDeleted = onDeleted
    }

    var body: some View {
        ScrollViewReader { proxy in
            Form {
                content
            }
            // 欄までしか自動では送られず、下に出る理由がキーボードに隠れる。
            .onChange(of: viewModel.addDishMessage != nil) { _, hasMessage in
                guard hasMessage else { return }
                withAnimation { proxy.scrollTo(Self.addDishRowID, anchor: .bottom) }
            }
        }
        .navigationTitle(Text(L10n.mealDetailTitle))
        .navigationBarTitleDisplayMode(.inline)
        .confirmsDiscardOnBack(viewModel)
        .task { await viewModel.load() }
        .toolbar {
            // 複数行入力では改行が入力になる。閉じる手段がないと入力が詰まる。
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                // 追加欄は確定キーで閉じられ、出すと「追加」に重なる。
                // 項目ごと外すと、2 回目に開いたとき欄がキーボードに隠れる。
                if !isAddingDish {
                    Button(String(localized: L10n.commonDone)) { isEditingText = false }
                }
            }
        }
        .alert(
            Text(L10n.mealDetailDeleteConfirm), isPresented: $isConfirmingDelete
        ) {
            Button(String(localized: L10n.commonCancel), role: .cancel) {}
            Button(String(localized: L10n.mealDetailDelete), role: .destructive) {
                Task { if await viewModel.deleteMeal() { onDeleted() } }
            }
        } message: {
            Text(L10n.mealDetailDeleteMessage)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            ProgressView().frame(maxWidth: .infinity)
        case .failed(let message):
            Text(message).foregroundStyle(.secondary)
        case .loaded(let detail):
            photoSection(detail)
            dishSection(detail)
            noteSection(detail)

            if let message = viewModel.errorMessage {
                Section { InlineErrorView(message: message) }
            }

            saveSection
            deleteSection
        }
    }

    private func photoSection(_ detail: MealDetail) -> some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Array(detail.meal.photoIDs.enumerated()), id: \.element) { index, photoID in
                        PhotoImageView(photoID: photoID, size: .hero)
                            .frame(width: 160, height: 160)
                            .clipShape(RoundedRectangle(cornerRadius: CornerRadius.card, style: .continuous))
                            .accessibilityLabel(
                                Text(L10n.a11yPhotoIndex(index + 1, detail.meal.photoIDs.count))
                            )
                    }
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text(detail.meal.occurredAt, format: Date.FormatStyle(date: .long, time: .shortened))
        }
    }

    private func dishSection(_ detail: MealDetail) -> some View {
        Section {
            ForEach(detail.dishes) { entry in
                MealDishRowView(
                    entry: entry,
                    isExpanded: viewModel.isExpanded(dishID: entry.dish.id),
                    draft: viewModel.recipeDraft(for: entry.dish.id),
                    name: Binding(
                        get: { viewModel.dishName(for: entry.dish.id) },
                        set: { viewModel.setDishName($0, for: entry.dish.id) }
                    ),
                    nameMessage: viewModel.dishNameMessage(for: entry.dish.id),
                    isEditingText: $isEditingText,
                    onToggle: {
                        Task { await viewModel.toggleExpansion(dishID: entry.dish.id) }
                    },
                    onAddLink: {
                        Task { await viewModel.addLink(dishID: entry.dish.id) }
                    },
                    onRemoveLink: { linkID in
                        Task { await viewModel.removeLink(dishID: entry.dish.id, linkID: linkID) }
                    },
                    onAddPhotos: { images in
                        Task { await viewModel.addRecipePhotos(dishID: entry.dish.id, images: images) }
                    },
                    onRemovePhoto: { photoID in
                        Task { await viewModel.removeRecipePhoto(dishID: entry.dish.id, photoID: photoID) }
                    },
                    onOpenHistory: { onSelectDish(entry.dish.id) }
                )
                // 打ち間違えた料理を、記録ごと消さずに外せるようにする。
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        Task { await viewModel.removeDish(entry: entry) }
                    } label: {
                        Label(L10n.mealDetailRemoveDish, systemImage: "minus.circle")
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    TextField(String(localized: L10n.mealDetailAddDish), text: $viewModel.dishNameDraft)
                        .submitLabel(.done)
                        .focused($isAddingDish)
                        .onSubmit { Task { await viewModel.addDish() } }
                    Button {
                        Task { await viewModel.addDish() }
                    } label: {
                        Text(L10n.mealDetailAdd)
                            .frame(minWidth: 44, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    // 既定のスタイルは行全体を押せる範囲にしてしまう。
                    .buttonStyle(.borderless)
                    .disabled(!viewModel.canAddDish)
                }
                if let message = viewModel.addDishMessage {
                    InlineErrorView(message: message)
                        // 「追加」の高さが伸びる分に押され、大きな文字で「…」になる。
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .id(Self.addDishRowID)
        } header: {
            Text(L10n.mealDetailDishesSection)
        } footer: {
            if detail.hasDishes {
                Text(L10n.mealDetailDishHint)
            }
        }
    }

    private func noteSection(_ detail: MealDetail) -> some View {
        Section(String(localized: L10n.mealDetailNoteSection)) {
            TextField(String(localized: L10n.mealDetailNote), text: $viewModel.noteDraft, axis: .vertical)
                .lineLimit(3...8)
                .focused($isEditingText)
        }
    }

    private var saveSection: some View {
        Section {
            Button {
                isEditingText = false
                isAddingDish = false
                Task { await viewModel.saveAll() }
            } label: {
                // 高さは行に任せる。数値で合わせると Dynamic Type や
                // OS 更新で削除ボタンと揃わなくなる。
                Text(L10n.mealDetailSave)
                    .fontWeight(.semibold)
                    .foregroundStyle(viewModel.hasUnsavedChanges ? Color.white : Color.secondary)
                    .frame(maxWidth: .infinity)
            }
            .disabled(!viewModel.hasUnsavedChanges)
            // 主要な操作はこの画面で保存だけ。塗りつぶしは 1 つに絞る。
            // buttonStyle ではなく行の背景を変え、削除ボタンと高さを揃える。
            .listRowBackground(
                viewModel.hasUnsavedChanges ? AppColor.prominentFill : Color(.secondarySystemGroupedBackground)
            )

            // 未保存の注記は Section の footer にしない。変更が無いときも
            // 空の footer が高さを取り、削除ボタンとの間が空く。
            if viewModel.hasUnsavedChanges {
                Text(L10n.mealDetailUnsavedHint)
                    .appFont(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var deleteSection: some View {
        Section {
            // 破壊的操作は中央に寄せる。左寄せだと項目のラベルに見え、
            // 押せることが伝わらない（設定・連絡先などの純正アプリに倣う）。
            Button(role: .destructive) {
                isConfirmingDelete = true
            } label: {
                Text(L10n.mealDetailDelete)
                    .frame(maxWidth: .infinity)
            }
        }
        // 保存の直下に置く。標準の節間だと同じ操作群に見えないほど離れる。
        .listSectionSpacing(8)
    }
}
