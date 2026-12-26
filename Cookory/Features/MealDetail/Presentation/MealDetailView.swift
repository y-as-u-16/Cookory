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
    private static let errorRowID = "errorRow"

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
            .contentMargins(.top, 8, for: .scrollContent)
            // 欄までしか自動では送られず、下に出る理由がキーボードに隠れる。
            .onChange(of: viewModel.addDishMessage != nil) { _, hasMessage in
                guard hasMessage else { return }
                withAnimation { proxy.scrollTo(Self.addDishRowID, anchor: .bottom) }
            }
            .onChange(of: isAddingDish) { _, isAdding in
                guard isAdding else { return }
                withAnimation { proxy.scrollTo(Self.addDishRowID, anchor: .bottom) }
            }
            // 出る前に送っても、キーボードの上の帯のぶん足りず、候補が覆われて押せない。
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                guard isAddingDish else { return }
                withAnimation { proxy.scrollTo(Self.addDishRowID, anchor: .bottom) }
            }
            // 保存ボタンは画面の上にあり、失敗の理由が見えない所に出ることがある。
            .onChange(of: viewModel.errorMessage != nil) { _, hasMessage in
                guard hasMessage else { return }
                withAnimation { proxy.scrollTo(Self.errorRowID, anchor: .center) }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .confirmsDiscardOnBack(viewModel)
        .task { await viewModel.load() }
        .toolbar {
            // 画面の下に置くと、下のタブと重なって見える。
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: L10n.mealDetailSave), action: save)
                    .disabled(!viewModel.hasUnsavedChanges)
                    .barItemTypeSize()
            }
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

    private var title: Text {
        guard let meal = viewModel.detail?.meal else { return Text(L10n.mealDetailTitle) }
        let isThisYear = Calendar.current.isDate(meal.occurredAt, equalTo: Date(), toGranularity: .year)
        let day = Date.FormatStyle.dateTime.month().day().hour().minute()
        return Text(meal.occurredAt, format: isThisYear ? day : day.year())
    }

    private func save() {
        isEditingText = false
        isAddingDish = false
        Task { await viewModel.saveAll() }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            ProgressView().frame(maxWidth: .infinity)
        case .failed(let message):
            Text(message).foregroundStyle(.secondary)
        case .loaded(let detail):
            Section {
                MealPhotoPanel(photoIDs: detail.meal.photoIDs)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            dishSections(detail)
            addDishSection(detail)
            dateSection
            noteSection(detail)

            if let message = viewModel.errorMessage {
                Section { InlineErrorView(message: message) }.id(Self.errorRowID)
            }

            deleteSection
        }
    }

    private func dishSections(_ detail: MealDetail) -> some View {
        ForEach(detail.dishes) { entry in
            Section {
                MealDishRowView(
                    entry: entry,
                    isExpanded: viewModel.isExpanded(dishID: entry.dish.id),
                    draft: viewModel.recipeDraft(for: entry.dish.id),
                    name: Binding(
                        get: { viewModel.dishName(for: entry.dish.id) },
                        set: { viewModel.setDishName($0, for: entry.dish.id) }
                    ),
                    rating: Binding(
                        get: { viewModel.rating(for: entry.log.id) },
                        set: { viewModel.setRating($0, for: entry.log.id) }
                    ),
                    tip: Binding(
                        get: { viewModel.tip(for: entry.log.id) },
                        set: { viewModel.setTip($0, for: entry.log.id) }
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
        }
    }

    private func addDishSection(_ detail: MealDetail) -> some View {
        let suggestions = visibleSuggestions(for: detail)
        return Section {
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
                if !suggestions.isEmpty {
                    DishSuggestionStrip(suggestions: suggestions, onSelect: addSuggestion)
                }
            }
            .id(Self.addDishRowID)
        } footer: {
            if detail.hasDishes {
                Text(L10n.mealDetailDishHint)
            }
        }
    }

    /// 料理を足し終えたら場所を取らないよう、入力中か、まだ 1 品も無いときだけ出す。
    private func visibleSuggestions(for detail: MealDetail) -> [CookbookItem] {
        isAddingDish || !detail.hasDishes ? viewModel.dishSuggestions : []
    }

    private func addSuggestion(_ suggestion: CookbookItem) {
        // 変換中の文字は、欄を離れて確定させないと、空にしたあとの欄に戻ってくる。
        isAddingDish = false
        Task { await viewModel.addSuggestedDish(suggestion) }
    }

    private var dateSection: some View {
        Section {
            DatePicker(
                String(localized: L10n.mealDetailDate),
                selection: Binding(
                    get: { viewModel.occurredAt }, set: { viewModel.setOccurredAt($0) }
                ),
                in: ...Date()
            )
        }
    }

    private func noteSection(_ detail: MealDetail) -> some View {
        Section(String(localized: L10n.mealDetailNoteSection)) {
            TextField(String(localized: L10n.mealDetailNote), text: $viewModel.noteDraft, axis: .vertical)
                .lineLimit(3...8)
                .focused($isEditingText)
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
    }
}
