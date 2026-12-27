import SwiftUI

/// 起動状態に応じて画面を出し分ける。
struct RootView: View {
    @Environment(AppEnvironment.self) private var appEnvironment

    /// スプラッシュを見せ終えたか。読み込みが速く終わっても
    /// 一瞬で消えると点滅に見えるため、最低表示時間を設ける。
    @State private var hasFinishedSplash = false

    /// 最低表示時間。これ以上待たせない。起動から記録までを速く保つため。
    static let minimumSplashDuration: Duration = .milliseconds(900)

    /// 読み込みが終わり、かつ最低表示時間を過ぎたら本編を出す。
    /// 片方だけで判定すると、読み込みが遅いときに空白の画面が出る。
    private var isShowingSplash: Bool {
        if case .loading = appEnvironment.state { return true }
        return !hasFinishedSplash
    }

    var body: some View {
        ZStack {
            content
            if isShowingSplash {
                SplashView().transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.4), value: isShowingSplash)
        .task {
            try? await Task.sleep(for: Self.minimumSplashDuration)
            hasFinishedSplash = true
        }
    }

    @ViewBuilder
    private var content: some View {
        switch appEnvironment.state {
        case .loading:
            // スプラッシュが覆っているので何も出さない。
            Color.clear
        case .ready(let container):
            MainTabView(container: container, routers: appEnvironment.routers)
        case .failed:
            ContentUnavailableView(
                String(localized: L10n.loadFailedTitle),
                systemImage: "exclamationmark.triangle",
                description: Text(L10n.loadFailedDescription)
            )
        }
    }
}

/// 4 つのタブ。それぞれが独立した NavigationStack を持つ。
private struct MainTabView: View {
    let container: DependencyContainer
    let routers: [AppTab: AppRouter]

    @State private var selectedTab: AppTab = .home

    var body: some View {
        TabView(selection: $selectedTab) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                // 検索は role を与えると、OS が専用の位置と見た目に昇格させる。
                if tab == .search {
                    Tab(value: tab, role: .search) { stack(for: tab) }
                } else {
                    Tab(tab.title, systemImage: tab.systemImage, value: tab) {
                        stack(for: tab)
                    }
                }
            }
        }
        // 写真を主役にするため、スクロール中はタブバーを畳む。
        .tabBarMinimizeBehavior(.onScrollDown)
        .dependencies(container)
    }

    private func stack(for tab: AppTab) -> some View {
        TabStack(
            tab: tab,
            container: container,
            router: routers[tab] ?? AppRouter(),
            selectedTab: $selectedTab
        )
    }
}

/// 1 タブ分の NavigationStack。
private struct TabStack: View {
    let tab: AppTab
    let container: DependencyContainer
    @Bindable var router: AppRouter
    @Binding var selectedTab: AppTab
    @State private var capturePicker = CapturePicker()
    @Environment(AdsGate.self) private var adsGate
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack(path: $router.stackPath) {
            root
                .navigationDestination(for: AppRoute.self) { route in
                    destination(for: route)
                }
        }
        .capturePicker(capturePicker, onPick: showCapture)
        .environment(router)
        .discardConfirmation(router: router)
        .task(id: adsTrigger) { await prepareAds() }
    }

    private var adsTrigger: AdsPreparationTrigger {
        AdsPreparationTrigger(
            isActive: scenePhase == .active,
            isHomeSelected: tab == .home && selectedTab == .home,
            isAtRoot: router.path.isEmpty,
            isCovered: capturePicker.isShowingCamera || capturePicker.isShowingLibrary
                || router.isConfirmingDiscard
        )
    }

    private func prepareAds() async {
        guard adsTrigger.isAtHome, adsTrigger.isReady(hasRecordedMeal: await hasRecordedMeal()) else { return }
        if await adsGate.mayPrompt() {
            // 起動画面や、前の画面が閉じる動きに確認を重ねない。
            try? await Task.sleep(for: .seconds(1))
        }
        guard !Task.isCancelled else { return }
        // 確認の画面が出ると scenePhase が変わって task は取り消されるため、最後まで走る別の Task に渡す。
        Task { await adsGate.prepare(canInterrupt: { adsTrigger.isAtHome }) }
    }

    private func hasRecordedMeal() async -> Bool {
        // 読めないときは画面側が失敗を伝える。広告は次にホームへ戻ったときに確かめ直す。
        let recent = try? await container.mealRepository.fetchRecent(limit: 1)
        return recent?.isEmpty == false
    }

    /// カメラや写真選びが閉じる裏で進める。動きを付けると、閉じる動きと重なって
    /// 元の画面がちらつく。
    private func showCapture(_ photos: CapturedPhotos) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { router.showCapture(photos) }
    }

    @ViewBuilder
    private var root: some View {
        switch tab {
        case .home:
            HomeView(
                viewModel: HomeViewModel(getHomeContent: container.getHomeContent),
                onRecord: { capturePicker.open(on: nil) },
                onImportPhotos: { router.push(.importPhotos([])) },
                onSelectMeal: { router.push(.mealDetail($0)) },
                onSelectDish: { router.push(.dishDetail($0)) }
            )
            .toolbar { settingsButton }
        case .calendar:
            CalendarView(
                viewModel: CalendarViewModel(
                    query: container.calendarMealQuery,
                    deleteMealRecord: container.deleteMealRecord
                ),
                onSelectMeal: { router.push(.mealDetail($0)) },
                onRecord: { capturePicker.open(on: $0) },
                onShowSummary: { router.push(.monthlySummary($0)) }
            )
            .toolbar { settingsButton }
        case .cookbook:
            CookbookView(
                viewModel: CookbookViewModel(query: container.cookbookQuery),
                onSelectDish: { router.push(.dishDetail($0)) }
            )
            .toolbar { settingsButton }
        case .search:
            SearchView(
                viewModel: SearchViewModel(
                    query: container.searchQuery, cookbookQuery: container.cookbookQuery
                ),
                onSelectDish: { router.push(.dishDetail($0)) },
                onSelectMeal: { router.push(.mealDetail($0)) }
            )
            .toolbar { settingsButton }
        }
    }

    private var settingsButton: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button { router.push(.settings) } label: {
                Image(systemName: "gearshape")
            }
            .accessibilityLabel(Text(L10n.settingsOpen))
            .barItemTypeSize()
        }
    }

    @ViewBuilder
    private func destination(for route: AppRoute) -> some View {
        switch route {
        case .mealDetail(let id):
            MealDetailView(
                viewModel: router.unsavedModel(for: route) ?? MealDetailViewModel(
                    mealID: id,
                    getMealDetail: container.getMealDetail,
                    getDishSuggestions: container.getDishSuggestions,
                    updateMealRecord: container.updateMealRecord,
                    assignDishToMeal: container.assignDishToMeal,
                    deleteMealRecord: container.deleteMealRecord,
                    editRecipe: container.editRecipe,
                    removeDishFromMeal: container.removeDishFromMeal
                ),
                onSelectDish: { router.push(.dishDetail($0)) },
                onDeleted: { router.pop() }
            )
        case .recipe(let id):
            RecipeEditorView(
                viewModel: router.unsavedModel(for: route)
                    ?? RecipeEditorViewModel(dishID: id, editRecipe: container.editRecipe)
            )
        case .dishDetail(let id):
            DishDetailView(
                viewModel: DishDetailViewModel(
                    dishID: id,
                    getDishHistory: container.getDishHistory,
                    shareDish: container.shareDish,
                    deleteDish: container.deleteDish
                ),
                onOpenRecipe: { router.push(.recipe(id)) },
                onDeleted: { router.pop() }
            )
        case .calendar(let month):
            CalendarView(
                viewModel: CalendarViewModel(
                    query: container.calendarMealQuery,
                    deleteMealRecord: container.deleteMealRecord,
                    now: month
                ),
                onSelectMeal: { router.push(.mealDetail($0)) },
                onRecord: { capturePicker.open(on: $0) },
                onShowSummary: { router.push(.monthlySummary($0)) }
            )
        case .cookbook:
            CookbookView(
                viewModel: CookbookViewModel(query: container.cookbookQuery),
                onSelectDish: { router.push(.dishDetail($0)) }
            )
        case .search:
            SearchView(
                viewModel: SearchViewModel(
                    query: container.searchQuery, cookbookQuery: container.cookbookQuery
                ),
                onSelectDish: { router.push(.dishDetail($0)) },
                onSelectMeal: { router.push(.mealDetail($0)) }
            )
        case .monthlySummary(let month):
            MonthlySummaryView(
                viewModel: MonthlySummaryViewModel(
                    month: month,
                    getMonthlySummary: container.getMonthlySummary,
                    shareMonth: container.shareMonth
                ),
                onSelectMeal: { router.push(.mealDetail($0)) }
            )
        case .capture(let photos):
            CaptureView(
                viewModel: CaptureViewModel(
                    createMealRecord: container.createMealRecord, day: photos.day
                ),
                photos: photos,
                onSaved: { router.replaceTop(with: .mealDetail($0)) },
                onSplitByDate: { router.replaceTop(with: .importPhotos($0)) },
                onChooseAgain: { capturePicker.open(on: photos.day) },
                onCancel: { router.pop() }
            )
            // 選び直した写真で差し替えたとき、前の写真の状態を引き継がない。
            .id(photos.id)
        case .importPhotos(let photos):
            PhotoImportView(
                viewModel: router.unsavedModel(for: route) ?? PhotoImportViewModel(
                    createMealRecord: container.createMealRecord,
                    photoReferenceQuery: container.photoReferenceQuery
                ),
                initialPhotos: photos,
                onSelectMeal: { router.push(.mealDetail($0)) },
                onDone: { router.pop() }
            )
        case .settings:
            SettingsView(
                viewModel: SettingsViewModel(exportData: container.exportData),
                onImportPhotos: { router.push(.importPhotos([])) }
            )
        }
    }
}

extension AppTab {
    var title: LocalizedStringResource {
        switch self {
        case .home: L10n.tabHome
        case .calendar: L10n.tabCalendar
        case .cookbook: L10n.tabCookbook
        case .search: L10n.tabSearch
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .calendar: "calendar"
        case .cookbook: "book"
        case .search: "magnifyingglass"
        }
    }
}
