import Foundation
import Observation

@MainActor
@Observable
final class MonthlySummaryViewModel {
    enum State: Equatable {
        case loading
        case loaded(MonthlySummary)
        case failed(LocalizedStringResource)
    }

    private(set) var state: State = .loading
    /// 共有用に書き出した画像。共有シートへ渡す。
    private(set) var shareImage: ShareImage?
    private(set) var isPreparingShare = false
    private(set) var shareError: LocalizedStringResource?

    private let month: Date
    private let getMonthlySummary: GetMonthlySummaryUseCase
    private let shareMonth: ShareMonthUseCase
    private let calendar: Calendar

    init(
        month: Date,
        getMonthlySummary: GetMonthlySummaryUseCase,
        shareMonth: ShareMonthUseCase,
        calendar: Calendar = .current
    ) {
        self.month = month
        self.getMonthlySummary = getMonthlySummary
        self.shareMonth = shareMonth
        self.calendar = calendar
    }

    var summary: MonthlySummary? {
        guard case .loaded(let summary) = state else { return nil }
        return summary
    }

    /// 記録を消して戻ると 0 件になることがある。空の画像は共有させない。
    var canShare: Bool { (summary?.mealCount ?? 0) > 0 }

    func load() async {
        do {
            state = .loaded(try await getMonthlySummary.execute(month: month, calendar: calendar))
        } catch {
            state = .failed(L10n.errorLoad)
        }
    }

    func prepareShare(locale: Locale) async {
        guard !isPreparingShare, canShare, let summary else { return }
        isPreparingShare = true
        defer { isPreparingShare = false }

        do {
            shareImage = ShareImage(data: try await shareMonth.execute(summary: summary, locale: locale))
            shareError = nil
        } catch {
            shareError = L10n.errorGeneric
        }
    }

    func dismissShare() {
        shareImage = nil
    }
}
