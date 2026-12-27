import SwiftUI

/// 1 か月に作った料理を、写真でふり返る画面。
struct MonthlySummaryView: View {
    @State private var viewModel: MonthlySummaryViewModel
    @State private var bannerAd = BannerAdLoader()
    @Environment(\.locale) private var locale

    private let onSelectMeal: (UUID) -> Void

    init(viewModel: MonthlySummaryViewModel, onSelectMeal: @escaping (UUID) -> Void) {
        _viewModel = State(wrappedValue: viewModel)
        self.onSelectMeal = onSelectMeal
    }

    var body: some View {
        ScrollView {
            content.padding()
        }
        .loadsBannerAd(bannerAd, when: viewModel.summary?.photos.isEmpty == false)
        // 写真の多い月を下まで送っていても、失敗に気づけるようにする。
        .safeAreaInset(edge: .top) {
            if let message = viewModel.shareError {
                InlineErrorView(message: message).padding().background(.bar)
            }
        }
        .navigationTitle(Text(L10n.monthTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { shareButton }
        .sheet(
            isPresented: Binding(
                get: { viewModel.shareImage != nil },
                set: { if !$0 { viewModel.dismissShare() } }
            )
        ) {
            if let image = viewModel.shareImage, let summary = viewModel.summary {
                ShareSheetView(
                    image: image,
                    description: Text(summary.month, format: .dateTime.year().month(.wide))
                )
            }
        }
        // 詳細画面で直したり消したりして戻ったときに反映させる。
        .onAppear { Task { await viewModel.load() } }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            ProgressView().frame(maxWidth: .infinity)
        case .failed(let message):
            Text(message).foregroundStyle(.secondary)
        case .loaded(let summary):
            VStack(alignment: .leading, spacing: 24) {
                MonthlySummaryPanel(summary: summary)
                MonthlyPhotoGrid(photos: summary.photos, onSelectMeal: onSelectMeal)
                BannerAdSlot(loader: bannerAd)
            }
        }
    }

    @ViewBuilder
    private var shareButton: some View {
        if viewModel.canShare {
            Button {
                Task { await viewModel.prepareShare(locale: locale) }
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
}

private struct MonthlySummaryPanel: View {
    let summary: MonthlySummary

    var body: some View {
        CardPhotoReader(photoID: summary.photos.first?.photoID) { _, tint in
            VStack(alignment: .leading, spacing: 8) {
                Text(summary.month, format: .dateTime.year().month(.wide))
                    .appFont(.title1, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                if summary.mealCount == 0 {
                    Text(L10n.calendarMonthEmpty).appFont(.headline)
                } else {
                    Text(L10n.monthDays(summary.dayCount)).appFont(.title3, weight: .semibold)
                    Text(
                        summary.dishCount == 0
                            ? L10n.monthMeals(summary.mealCount)
                            : L10n.monthMealsAndDishes(summary.mealCount, summary.dishCount)
                    )
                    .appFont(.subheadline)
                }
                if let topDish = summary.topDish {
                    Text(L10n.monthTopDish(topDish.name, topDish.count)).appFont(.subheadline)
                }
            }
            .foregroundStyle(AppColor.cardInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(
                tint, in: RoundedRectangle(cornerRadius: CornerRadius.panel, style: .continuous)
            )
        }
    }
}

private struct MonthlyPhotoGrid: View {
    let photos: [MonthlyPhoto]
    let onSelectMeal: (UUID) -> Void

    @Environment(\.locale) private var locale
    private static let plateSize: CGFloat = 104
    /// 特大の文字では、日付が列に収まらず途中で折り返す。
    @ScaledMetric(relativeTo: .caption) private var columnWidth = plateSize

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: columnWidth), spacing: 12)], spacing: 16
        ) {
            ForEach(photos) { photo in
                Button { onSelectMeal(photo.mealID) } label: { cell(photo) }
                    .buttonStyle(.plain)
            }
        }
    }

    private func cell(_ photo: MonthlyPhoto) -> some View {
        VStack(spacing: 6) {
            CardPhotoReader(photoID: photo.photoID) { image, tint in
                DishPlate(image: image?.image, size: Self.plateSize, emptyFill: AnyShapeStyle(tint))
            }
            Text(photo.takenAt, format: .dateTime.month().day())
                .appFont(.caption1)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(photo.takenAt, format: .dateTime.month().day()))
        .accessibilityValue(Text(photo.dishNames.formatted(.list(type: .and).locale(locale))))
    }
}
