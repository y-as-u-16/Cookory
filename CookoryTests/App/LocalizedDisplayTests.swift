import Foundation
import Testing
@testable import Cookory

/// 設定で選んだ言語が、端末の言語と違っていても表示に効くこと。
@MainActor
struct LocalizedDisplayTests {
    private let english = Locale(identifier: "en_US")
    private let japanese = Locale(identifier: "ja_JP")

    private func text(_ resource: LocalizedStringResource, in locale: Locale) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }

    private func history(cookCount: Int) throws -> DishHistory {
        let dish = Dish(name: try #require(DishName("唐揚げ")))
        return DishHistory(dish: dish, entries: (0..<cookCount).map { _ in
            DishHistoryEntry(
                log: DishLog(dishID: dish.id, mealRecordID: UUID(), cookedAt: Date()), photoID: nil
            )
        })
    }

    private func containsJapanese(_ text: String) -> Bool {
        text.range(of: "[\\p{Han}\\p{Hiragana}\\p{Katakana}]", options: .regularExpression) != nil
    }

    // MARK: - 日付と曜日

    @Test func 最後に作った日は言語に合わせて並ぶ() throws {
        let date = try #require(Calendar.current.date(
            from: DateComponents(year: 2026, month: 12, day: 23, hour: 12)
        ))

        #expect(text(L10n.dishLastCooked(date), in: english).contains("12/23/2026"))
        #expect(text(L10n.dishLastCooked(date), in: japanese).contains("2026/12/23"))
    }

    @Test func 曜日は言語に合わせて変わる() {
        let viewModel = makeCalendar(firstWeekday: 1)

        #expect(viewModel.weekdaySymbols(locale: english).first == "Sun")
        #expect(viewModel.weekdaySymbols(locale: japanese).first == "日")
    }

    /// 言語を変えても、週の始まりは端末の設定のまま。日付のマスとずれてはならない。
    @Test func 言語を変えても週の始まりは変わらない() {
        let viewModel = makeCalendar(firstWeekday: 2)

        #expect(viewModel.weekdaySymbols(locale: english).first == "Mon")
        #expect(viewModel.weekdaySymbols(locale: english).last == "Sun")
    }

    private func makeCalendar(firstWeekday: Int) -> CalendarViewModel {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = japanese
        calendar.firstWeekday = firstWeekday
        return CalendarViewModel(
            query: StubCalendarMealQuery(),
            deleteMealRecord: DeleteMealRecordUseCase(
                mealRepository: InMemoryMealRecordRepository(),
                dishRepository: InMemoryDishRepository(),
                imageStorage: InMemoryImageStorage()
            ),
            calendar: calendar
        )
    }

    // MARK: - 共有画像

    @Test(arguments: [0, 1, 3])
    func 共有画像の一文は英語でも出る(cookCount: Int) throws {
        let headline = ShareDishUseCase.headline(for: try history(cookCount: cookCount))

        #expect(!containsJapanese(text(headline, in: english)))
        #expect(containsJapanese(text(headline, in: japanese)))
    }

    // MARK: - エラー文とライセンス

    @Test func エラー文とライセンスは英語でも出る() {
        let messages = [
            L10n.errorDishNameRequired,
            L10n.errorDishNameTooLong(DishName.maxLength),
            L10n.errorDishNameDuplicate,
            L10n.errorDishAlreadyAdded,
            L10n.errorNoPhoto,
            L10n.settingsLicenseBody,
        ]

        for message in messages {
            #expect(!containsJapanese(text(message, in: english)))
            #expect(containsJapanese(text(message, in: japanese)))
        }
    }
}
