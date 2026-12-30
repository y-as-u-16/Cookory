import SwiftUI

/// 今日記録することと、次に作る料理を思い出すことが目的（APP_DESIGN.md #7）。
///
/// 記録が増えるほど出せるものが増える構成にしている。ただし
/// 「あと N 件で解放」のような提示はしない。数を追わせると、
/// 料理そのものの楽しさが目的から手段へ変わる。
struct HomeView: View {
    @State private var viewModel: HomeViewModel
    @State private var bannerAd = BannerAdLoader(maxHeight: 50, reservesSpace: true)
    private let onRecord: () -> Void
    private let onImportPhotos: () -> Void
    private let onSelectMeal: (UUID) -> Void
    private let onSelectDish: (UUID) -> Void

    init(
        viewModel: HomeViewModel,
        onRecord: @escaping () -> Void,
        onImportPhotos: @escaping () -> Void,
        onSelectMeal: @escaping (UUID) -> Void,
        onSelectDish: @escaping (UUID) -> Void
    ) {
        _viewModel = State(wrappedValue: viewModel)
        self.onRecord = onRecord
        self.onImportPhotos = onImportPhotos
        self.onSelectMeal = onSelectMeal
        self.onSelectDish = onSelectDish
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                content
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .loadsBannerAd(bannerAd, when: showsAd)
        .navigationTitle(Text(L10n.homeTitle))
        // 詳細画面で削除して戻ったときに反映させるため、表示のたびに取り直す。
        .onAppear { Task { await viewModel.load() } }
        .refreshable { await viewModel.load() }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
        case .failed(let message):
            Text(message).foregroundStyle(.secondary)
        case .loaded(let content) where content.isEmpty:
            emptyState
        case .loaded(let content):
            loadedContent(content)
        }
    }

    // MARK: - 記録がある状態

    private var showsAd: Bool { viewModel.content != nil }

    @ViewBuilder
    private func loadedContent(_ content: HomeContent) -> some View {
        if content.summary.isWorthShowing {
            summaryLine(content.summary)
        }

        if let latest = content.recentMeals.first {
            Button { onSelectMeal(latest.meal.id) } label: {
                MealHeroCard(recent: latest, latestDish: content.latestDish)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("recentMealRow")
        }

        recordButtons

        // 2 件以下では画面が短い。3 件以上と同じ「最近の料理」の後に置くと、開いた直後に下のタブと重なる。
        if !content.summary.isWorthShowing {
            BannerAdSlot(loader: bannerAd)
        }

        // 2 件目以降を横に並べる。1 件しかないならヒーローで足りる。
        if content.recentMeals.count > 1 {
            TitledSection(title: L10n.homeRecentTitle) {
                mealCarousel(Array(content.recentMeals.dropFirst())) {
                    Text($0, format: .relative(presentation: .named))
                }
            }
        }

        if content.summary.isWorthShowing {
            BannerAdSlot(loader: bannerAd)
        }

        if !content.lastMonthMeals.isEmpty {
            TitledSection(title: L10n.homeLastMonthTitle) {
                mealCarousel(content.lastMonthMeals) {
                    Text($0, format: .dateTime.month().day())
                }
            }
        }

        if !content.forgottenDishes.isEmpty {
            TitledSection(title: L10n.homeForgottenTitle) {
                forgottenRow(content.forgottenDishes)
            }
        }
    }

    /// 続いていることだけを伝える。途切れても責めない書き方にする。
    private func summaryLine(_ summary: CookingSummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.homeWeeklyCount(summary.daysCookedThisWeek))
                .appFont(.title3, weight: .semibold)
            Text(L10n.homeTotalCount(summary.totalRecords, summary.distinctDishes))
                .appFont(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func mealCarousel(
        _ meals: [RecentMeal], date: @escaping (Date) -> Text
    ) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 12) {
                ForEach(meals) { recent in
                    Button { onSelectMeal(recent.meal.id) } label: {
                        DishCard(
                            title: recent.title ?? "",
                            subtitle: date(recent.meal.occurredAt),
                            photoID: recent.meal.photoIDs.first
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 1)
        }
        // 端まで写真を見せつつ、次のカードが覗く形にする。
        .scrollClipDisabled()
    }

    private func forgottenRow(_ dishes: [ForgottenDish]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 12) {
                ForEach(dishes) { forgotten in
                    Button { onSelectDish(forgotten.dish.id) } label: {
                        DishCard(
                            title: forgotten.dish.name.value,
                            subtitle: Text(L10n.daysSinceLastCooked(forgotten.daysSinceLastCooked)),
                            photoID: forgotten.latestPhotoID
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 1)
        }
        .scrollClipDisabled()
    }

    /// 昔の写真の入口は、記録が増えても残す。
    private var recordButtons: some View {
        VStack(spacing: 8) {
            recordButton
            Button(action: onImportPhotos) {
                Label(L10n.importTitle, systemImage: "photo.stack")
                    .appFont(.body)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("importPhotos")
        }
    }

    private var recordButton: some View {
        Button(action: onRecord) {
            Label(L10n.homeRecordButton, systemImage: "plus.circle.fill")
                .appFont(.title3, weight: .semibold)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
        }
        .buttonStyle(.borderedProminent)
        .tint(AppColor.prominentFill)
    }

    // MARK: - 記録が無い状態

    /// 空の枠を薄く見せる。写真中心のアプリでは「ここに写真が入る」ことを
    /// 図で示すほうが、イラストや文章より伝わる。
    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 20) {
            GhostMealCard()
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.homeEmptyTitle).appFont(.headline)
                Text(L10n.homeEmptyDescription)
                    .appFont(.subheadline)
                    .foregroundStyle(.secondary)
            }

            recordButtons

            BannerAdSlot(loader: bannerAd)
        }
        .padding(.top, 8)
    }
}

/// 見出し付きのまとまり。SwiftUI の Section は List 前提のため自前で持つ。
private struct TitledSection<Content: View>: View {
    let title: LocalizedStringResource
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).appFont(.headline)
            content
        }
    }
}
