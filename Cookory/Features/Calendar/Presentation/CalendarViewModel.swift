import Foundation
import Observation

@MainActor
@Observable
final class CalendarViewModel {
    private(set) var summaries: [CalendarDaySummary] = []
    private(set) var selectedDayMeals: [CalendarMeal] = []
    private(set) var monthMeals: [CalendarMeal] = []
    private(set) var selectedDate: Date?

    /// 月を読めなかったことは、日を選べても残す。消すと「記録がない」と見分けられない。
    private var monthError: LocalizedStringResource?
    private var actionError: LocalizedStringResource?
    var errorMessage: LocalizedStringResource? { monthError ?? actionError }

    /// 表示中の月の 1 日。
    private(set) var displayedMonth: Date

    private let query: CalendarMealQuery
    private let deleteMealRecord: DeleteMealRecordUseCase
    private let calendar: Calendar

    /// - Parameter calendar: 月の境界判定に使う。端末設定でずれないようテストから差し替える。
    init(
        query: CalendarMealQuery,
        deleteMealRecord: DeleteMealRecordUseCase,
        calendar: Calendar = .current,
        now: Date = Date()
    ) {
        self.query = query
        self.deleteMealRecord = deleteMealRecord
        self.calendar = calendar
        self.displayedMonth = calendar.startOfMonth(for: now)
    }

    func load() async {
        do {
            summaries = try await query.daySummaries(inMonthOf: displayedMonth, calendar: calendar)
            monthMeals = try await query.meals(inMonthOf: displayedMonth, calendar: calendar)
            monthError = nil
            actionError = nil
        } catch {
            // 前の月の記録が、新しい月の題名の下に残るのを防ぐ。
            summaries = []
            monthMeals = []
            monthError = L10n.errorLoad
        }
    }

    func showPreviousMonth() async {
        guard let previous = calendar.date(byAdding: .month, value: -1, to: displayedMonth) else { return }
        displayedMonth = previous
        clearSelection()
        await load()
    }

    func showNextMonth() async {
        guard let next = calendar.date(byAdding: .month, value: 1, to: displayedMonth) else { return }
        displayedMonth = next
        clearSelection()
        await load()
    }

    /// 日付のマスを押したとき。選んでいる日をもう一度押すと、月の一覧に戻る。
    func toggleSelection(_ date: Date) async {
        // 日のマスの上から払うと、月が移ったあとに元の月の日が押されることがある。
        guard calendar.isDate(date, equalTo: displayedMonth, toGranularity: .month) else { return }
        if selectedDate == calendar.startOfDay(for: date) {
            clearSelection()
        } else {
            await select(date)
        }
    }

    func select(_ date: Date) async {
        selectedDate = calendar.startOfDay(for: date)
        do {
            selectedDayMeals = try await query.meals(on: date, calendar: calendar)
            actionError = nil
        } catch {
            selectedDayMeals = []
            actionError = L10n.errorLoad
        }
    }

    /// 記録を消す。写真と調理履歴も一緒に消える。
    func delete(mealID: UUID) async {
        do {
            try await deleteMealRecord.execute(id: mealID)
            actionError = nil
            await reload()
        } catch {
            actionError = L10n.errorGeneric
        }
    }

    /// 表示中の内容を取り直す。
    ///
    /// 詳細画面で記録を消して戻ったとき、消えたはずの記録が残らないようにする。
    /// `.task` は画面を積み直すまで再実行されないため、戻り際に明示して呼ぶ。
    func reload() async {
        await load()
        guard let selectedDate else { return }
        await select(selectedDate)
    }

    /// 下に並べる記録。日を選ぶ前は、その月の記録をすべて見せる。
    var listedMeals: [CalendarMeal] { selectedDate == nil ? monthMeals : selectedDayMeals }

    /// 月のまとめへ進めるか。日を選んでいる間は、その日の記録に絞って見せる。
    var canShowSummary: Bool { selectedDate == nil && !monthMeals.isEmpty }

    /// 選んでいる日に記録を足せるなら、その日。まだ来ていない日は今日の記録になるため除く。
    func recordableDay(now: Date = Date()) -> Date? {
        selectedDate.flatMap { $0 <= now ? $0 : nil }
    }

    func summary(for date: Date) -> CalendarDaySummary? {
        let day = calendar.startOfDay(for: date)
        return summaries.first { $0.date == day }
    }

    /// その月に並べる日付。週の頭揃えは View の責務なので日付だけ返す。
    var daysInDisplayedMonth: [Date] {
        guard let range = calendar.range(of: .day, in: .month, for: displayedMonth) else { return [] }
        return range.compactMap { day in
            calendar.date(byAdding: .day, value: day - 1, to: displayedMonth)
        }
    }

    /// 週の並びに合わせるため、月初の前に入れる空きマスの数。
    /// これが無いと 1 日が常に左端に来て、曜日と日付がずれる。
    var leadingBlankCount: Int {
        let weekday = calendar.component(.weekday, from: displayedMonth)
        return (weekday - calendar.firstWeekday + 7) % 7
    }

    /// 曜日の見出し。firstWeekday はロケールで変わるため並べ替える。
    ///
    /// 言語だけを差し替え、週の始まりは元の calendar から取る。
    /// locale を変えた Calendar は firstWeekday も変わり、日付のマスとずれる。
    func weekdaySymbols(locale: Locale) -> [String] {
        var localized = calendar
        localized.locale = locale
        let symbols = localized.shortStandaloneWeekdaySymbols
        let offset = calendar.firstWeekday - 1
        return Array(symbols[offset...] + symbols[..<offset])
    }

    private func clearSelection() {
        selectedDate = nil
        selectedDayMeals = []
    }
}

extension Calendar {
    func startOfMonth(for date: Date) -> Date {
        // 年と月だけに分けて戻すと、和暦の設定で昔の元号の年が今の元号に化ける。
        dateInterval(of: .month, for: date)?.start ?? startOfDay(for: date)
    }
}
