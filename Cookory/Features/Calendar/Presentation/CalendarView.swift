import SwiftUI

/// 写真中心の月間カレンダー（APP_DESIGN.md #9）。
struct CalendarView: View {
    @State private var viewModel: CalendarViewModel
    @State private var bannerAd = BannerAdLoader(maxHeight: 50, reservesSpace: true)
    @State private var pendingDeletion: UUID?
    @State private var isConfirmingDelete = false
    @Environment(\.locale) private var locale
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private let onSelectMeal: (UUID) -> Void
    /// 選んでいる日を渡す。選んでいなければ nil。
    private let onRecord: (Date?) -> Void
    /// 表示中の月を渡す。
    private let onShowSummary: (Date) -> Void

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
    private static let mealsTitleRowID = "mealsTitleRow"

    init(
        viewModel: CalendarViewModel,
        onSelectMeal: @escaping (UUID) -> Void,
        onRecord: @escaping (Date?) -> Void,
        onShowSummary: @escaping (Date) -> Void
    ) {
        _viewModel = State(wrappedValue: viewModel)
        self.onSelectMeal = onSelectMeal
        self.onRecord = onRecord
        self.onShowSummary = onShowSummary
    }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                // 固定すると、横向きや小さい端末で月の表が画面を埋め、記録まで届かない。
                Section { monthTable(proxy).cardListRow() }
                bannerRow
                mealsSection
            }
            .listStyle(.plain)
            .loadsBannerAd(bannerAd)
        }
        .navigationTitle(Text(L10n.calendarTitle))
        .navigationBarTitleDisplayMode(.inline)
        // List の行に置くと、行タップがボタンを吸収して個別に反応しない。
        .toolbar {
            monthNavigation
            // 日を見て「作ったのに残していない」と気づく場所。すぐ記録できるようにする。
            ToolbarItem(placement: .topBarTrailing) {
                Button { onRecord(viewModel.selectedDate) } label: { Image(systemName: "plus") }
                    .accessibilityLabel(Text(L10n.homeRecordButton))
                    .barItemTypeSize()
            }
        }
        // 詳細画面で削除して戻ったときに反映させるため、表示のたびに取り直す。
        .onAppear { Task { await viewModel.reload() } }
        // confirmationDialog だと iPhone でもリスト先頭を起点に吹き出してしまう。
        // alert は位置を持たないため、どの行から消しても同じ見え方になる。
        .alert(
            Text(L10n.mealDetailDeleteConfirm),
            isPresented: $isConfirmingDelete,
            presenting: pendingDeletion
        ) { mealID in
            Button(String(localized: L10n.commonCancel), role: .cancel) {
                pendingDeletion = nil
            }
            Button(String(localized: L10n.mealDetailDelete), role: .destructive) {
                pendingDeletion = nil
                Task { await viewModel.delete(mealID: mealID) }
            }
        } message: { _ in
            Text(L10n.mealDetailDeleteMessage)
        }
    }

    /// 閉じた枠を行として残すと、行の余白だけが空く。
    @ViewBuilder
    private var bannerRow: some View {
        if bannerAd.openHeight > 0 {
            BannerAdSlot(loader: bannerAd).cardListRow()
        }
    }

    private func monthTable(_ proxy: ScrollViewProxy) -> some View {
        VStack(spacing: 12) {
            weekdayHeader
            grid(proxy)
            if let message = viewModel.errorMessage {
                InlineErrorView(message: message)
            }
        }
        // .gesture だと、この上から始めた縦のスクロールが止まる。
        .simultaneousGesture(monthSwipe)
    }

    /// 横向きでは表の下が画面の外にあり、選んでも何も起きないように見える。
    private func scrollToSelectedDay(_ proxy: ScrollViewProxy) {
        guard viewModel.selectedDate != nil else { return }
        // 記録の行へ送ると、一覧の差し替えと重なって落ちる。必ずある見出しの行へ送る。
        withAnimation {
            proxy.scrollTo(Self.mealsTitleRowID, anchor: verticalSizeClass == .compact ? .top : nil)
        }
    }

    /// 横に払って月を移す。縦の動きが大きいときは一覧のスクロールとして扱う。
    private var monthSwipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                let horizontal = value.translation.width
                guard abs(horizontal) > abs(value.translation.height) else { return }
                Task {
                    if horizontal < 0 {
                        await viewModel.showNextMonth()
                    } else {
                        await viewModel.showPreviousMonth()
                    }
                }
            }
    }

    @ToolbarContentBuilder
    private var monthNavigation: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { Task { await viewModel.showPreviousMonth() } } label: {
                Image(systemName: "chevron.left")
            }
            .accessibilityLabel(Text(L10n.calendarPreviousMonth))
            .barItemTypeSize()
        }

        ToolbarItem(placement: .principal) {
            Text(viewModel.displayedMonth, format: .dateTime.year().month(.abbreviated))
                .appFont(.headline)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }

        // 右端は設定ボタンが使う。月送りは 2 つとも左へ寄せる。
        ToolbarItem(placement: .topBarLeading) {
            Button { Task { await viewModel.showNextMonth() } } label: {
                Image(systemName: "chevron.right")
            }
            .accessibilityLabel(Text(L10n.calendarNextMonth))
            .barItemTypeSize()
        }
    }

    private var weekdayHeader: some View {
        LazyVGrid(columns: Self.columns, spacing: 0) {
            ForEach(viewModel.weekdaySymbols(locale: locale), id: \.self) { symbol in
                Text(symbol).appFont(.caption2).foregroundStyle(.secondary)
            }
        }
        .dynamicTypeSize(...CalendarDayCell.largestTypeSize)
    }

    private func grid(_ proxy: ScrollViewProxy) -> some View {
        LazyVGrid(columns: Self.columns, spacing: 6) {
            // 月初を正しい曜日の位置から始める。
            ForEach(0..<viewModel.leadingBlankCount, id: \.self) { _ in
                Color.clear.frame(height: CalendarDayCell.height)
            }
            ForEach(viewModel.daysInDisplayedMonth, id: \.self) { day in
                Button {
                    Task {
                        await viewModel.toggleSelection(day)
                        scrollToSelectedDay(proxy)
                    }
                } label: {
                    CalendarDayCell(
                        date: day,
                        summary: viewModel.summary(for: day),
                        isSelected: viewModel.selectedDate == day
                    )
                }
                .buttonStyle(.plain)
                // 記録の有無は写真というグラフィックでしか示していない。
                // 読み上げには言葉で渡す。
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(day, format: .dateTime.month().day()))
                .accessibilityValue(
                    Text(viewModel.summary(for: day)
                        .map { L10n.a11yMealCount($0.mealCount) } ?? L10n.calendarNoRecord)
                )
                .accessibilityAddTraits(
                    viewModel.selectedDate == day ? [.isButton, .isSelected] : [.isButton]
                )
            }
        }
    }

    private var mealsSection: some View {
        Section {
            mealsHeader
            if viewModel.canShowSummary { summaryButton }
            ForEach(viewModel.listedMeals) { entry in
                Button { onSelectMeal(entry.id) } label: {
                    // 日付だけでは何を作った日か分からない。
                    MealRowView(
                        meal: entry.meal,
                        title: entry.dishNames.isEmpty ? nil : entry.dishNames.joined(separator: "・")
                    )
                }
                .buttonStyle(.plain)
                .cardListRow()
                // 端まで払っただけで消えると事故になる。確認を必ず通す。
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        pendingDeletion = entry.id
                        isConfirmingDelete = true
                    } label: {
                        Label(L10n.mealDetailDelete, systemImage: "trash")
                    }
                }
            }
        }
    }

    private var summaryButton: some View {
        Button { onShowSummary(viewModel.displayedMonth) } label: {
            HStack {
                Label(L10n.monthOpen, systemImage: "photo.on.rectangle.angled")
                Spacer()
                Image(systemName: "chevron.forward").accessibilityHidden(true)
            }
            .appFont(.body, weight: .semibold)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .foregroundStyle(Color.accentColor)
        .cardListRow()
    }

    /// 別の行に分けると、日を選んで見出しへ送ったとき、ボタンが画面の下に隠れたままになる。
    private var mealsHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            mealsTitle
            if viewModel.listedMeals.isEmpty, viewModel.errorMessage == nil {
                Text(viewModel.selectedDate == nil ? L10n.calendarMonthEmpty : L10n.calendarNoRecord)
                    .appFont(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let day = viewModel.recordableDay() { addButton(for: day) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardListRow()
        .id(Self.mealsTitleRowID)
    }

    private var mealsTitle: some View {
        Group {
            if let selectedDate = viewModel.selectedDate {
                Text(selectedDate, format: .dateTime.month().day().weekday())
            } else {
                Text(L10n.calendarMonthSection)
            }
        }
        .appFont(.headline)
        .accessibilityAddTraits(.isHeader)
    }

    /// 記録のある日は、記録より目立たせない。
    @ViewBuilder
    private func addButton(for day: Date) -> some View {
        let button = Button { onRecord(day) } label: {
            // List の中の Label は印が強調色になり、塗りつぶしたボタンに埋もれる。
            HStack(spacing: 8) {
                Image(systemName: "plus").accessibilityHidden(true)
                Text(L10n.calendarAddMeal(day))
            }
            .appFont(.body, weight: .semibold)
            .frame(maxWidth: .infinity, minHeight: 32)
        }
        if viewModel.listedMeals.isEmpty {
            button.buttonStyle(.borderedProminent).tint(AppColor.prominentFill)
        } else {
            button.buttonStyle(.bordered).tint(.accentColor)
        }
    }
}
