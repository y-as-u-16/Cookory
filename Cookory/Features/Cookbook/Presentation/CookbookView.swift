import SwiftUI

/// 実際に作った料理だけが並ぶ「わが家の料理図鑑」（APP_DESIGN.md）。
struct CookbookView: View {
    @State private var viewModel: CookbookViewModel
    @State private var bannerAd = BannerAdLoader(maxHeight: 50, reservesSpace: true)
    @Environment(\.dynamicTypeSize) private var typeSize
    private let onSelectDish: (UUID) -> Void

    init(viewModel: CookbookViewModel, onSelectDish: @escaping (UUID) -> Void) {
        _viewModel = State(wrappedValue: viewModel)
        self.onSelectDish = onSelectDish
    }

    var body: some View {
        ScrollView {
            if viewModel.isEmpty {
                emptyState.containerRelativeFrame(.vertical)
            } else {
                VStack(spacing: 12) {
                    grid(viewModel.items.prefix(itemsBeforeAd))
                    BannerAdSlot(loader: bannerAd)
                    if viewModel.items.count > itemsBeforeAd {
                        grid(viewModel.items.dropFirst(itemsBeforeAd))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                if viewModel.hasMore {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        // 取り直しの間は続きを読まない。見えたままだと .task が動き直さず、
                        // 読み込み中の表示が残り続けるので、終わったら改めて読む。
                        .task(id: viewModel.isReloading) { await viewModel.loadMore() }
                }
            }
        }
        .loadsBannerAd(bannerAd, when: showsAd)
        // 読み込みに失敗すると一覧が空になる。空状態と区別がつかないので、
        // 画面を占める形にして異常であることを伝える。
        .overlay {
            if let message = viewModel.errorMessage {
                ContentUnavailableView {
                    Label(L10n.errorTitle, systemImage: "exclamationmark.triangle")
                } description: {
                    Text(message)
                }
                .background(.background)
            }
        }
        .navigationTitle(Text(L10n.cookbookTitle))
        .toolbar { sortMenu }
        // 詳細画面で削除して戻ったときに反映させるため、表示のたびに取り直す。
        .onAppear { Task { await viewModel.reload() } }
        .refreshable { await viewModel.load() }
    }

    private func grid(_ items: ArraySlice<CookbookItem>) -> some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(items) { item in
                Button { onSelectDish(item.dish.id) } label: {
                    CookbookCardView(item: item)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("cookbookRow")
            }
        }
    }

    private var columnCount: Int { typeSize.isAccessibilitySize ? 1 : 2 }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: columnCount)
    }

    /// 3 段だと、開いた直後の広告が下のタブと重なり押し間違える。
    private var showsAd: Bool { viewModel.items.count > (Self.rowsBeforeAd - 1) * columnCount }
    private var itemsBeforeAd: Int { Self.rowsBeforeAd * columnCount }
    private static let rowsBeforeAd = 4

    private var sortMenu: some View {
        Menu {
            // Picker なら選択中の印を OS が描く。checkmark を手で組むと
            // 標準の見た目から外れる。
            Picker(String(localized: L10n.cookbookSortLabel), selection: sortBinding) {
                ForEach(CookbookSort.allCases, id: \.self) { sort in
                    Text(sort.displayName).tag(sort)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: "arrow.up.arrow.down")
        }
        .accessibilityLabel(Text(L10n.cookbookSortLabel))
        .barItemTypeSize()
    }

    private var sortBinding: Binding<CookbookSort> {
        Binding(
            get: { viewModel.sort },
            set: { sort in Task { await viewModel.changeSort(to: sort) } }
        )
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(L10n.cookbookEmptyTitle, systemImage: "book.closed")
        } description: {
            Text(L10n.cookbookEmptyDescription)
        }
    }
}

extension CookbookSort {
    /// 表示名は Presentation の責務。Domain 側には持たせない。
    var displayName: LocalizedStringResource {
        switch self {
        case .recentlyCooked: L10n.sortRecentlyCooked
        case .mostCooked: L10n.sortMostCooked
        case .notCookedRecently: L10n.sortNotCookedRecently
        case .favorite: L10n.sortFavorite
        case .name: L10n.sortName
        }
    }
}
