import Foundation
import Testing
@testable import Cookory

@MainActor
struct MonthlySummaryTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }()

    private func date(_ iso: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: "\(iso)+09:00"))
    }

    private func meal(_ iso: String, _ names: [String] = [], hasPhoto: Bool = true) throws -> CalendarMeal {
        CalendarMeal(
            meal: MealRecord(occurredAt: try date(iso), photoIDs: hasPhoto ? [UUID()] : []),
            dishNames: names
        )
    }

    private func summary(_ meals: [CalendarMeal]) throws -> MonthlySummary {
        MonthlySummary(month: try date("2026-09-01T00:00:00"), meals: meals, calendar: calendar)
    }

    @Test func 記録が0件でも数えられる() throws {
        let summary = try summary([])

        #expect(summary.mealCount == 0)
        #expect(summary.dayCount == 0)
        #expect(summary.topDish == nil)
        #expect(summary.highlights(limit: 9).isEmpty)
    }

    @Test func 同じ日は1日と数え料理は種類で数える() throws {
        let summary = try summary([
            meal("2026-09-03T19:00:00", ["唐揚げ", "味噌汁"]),
            meal("2026-09-03T08:00:00", ["味噌汁"]),
            meal("2026-09-01T12:00:00"),
        ])

        #expect(summary.mealCount == 3)
        #expect(summary.dayCount == 2)
        #expect(summary.dishCount == 2)
        #expect(summary.topDish == .init(name: "味噌汁", count: 2))
        #expect(try summary.photos.map(\.takenAt) == [
            date("2026-09-01T12:00:00"), date("2026-09-03T08:00:00"), date("2026-09-03T19:00:00"),
        ])
    }

    @Test func どれも1回ずつなら一番は出さない() throws {
        let summary = try summary([
            meal("2026-09-01T12:00:00", ["唐揚げ"]), meal("2026-09-02T12:00:00", ["カレー"]),
        ])

        #expect(summary.topDish == nil)
    }

    @Test func 同じ回数なら最近作ったほうが一番になる() throws {
        let summary = try summary([
            meal("2026-09-01T12:00:00", ["唐揚げ"]), meal("2026-09-02T12:00:00", ["カレー"]),
            meal("2026-09-03T12:00:00", ["唐揚げ"]), meal("2026-09-04T12:00:00", ["カレー"]),
        ])

        #expect(summary.topDish == .init(name: "カレー", count: 2))
    }

    @Test func 写真の無い記録は件数にだけ入る() throws {
        let summary = try summary([meal("2026-09-01T12:00:00", ["唐揚げ"], hasPhoto: false)])

        #expect(summary.mealCount == 1)
        #expect(summary.photos.isEmpty)
    }

    @Test func 共有する写真は違う料理を先に選び日付順に並べる() throws {
        let meals = try (1...20).map {
            try meal("2026-09-\(String(format: "%02d", $0))T12:00:00", ["定番"])
        } + [try meal("2026-09-25T12:00:00", ["ごちそう"])]
        let summary = try summary(meals)

        let highlights = summary.highlights(limit: 3)

        #expect(highlights.map(\.dishNames) == [["定番"], ["定番"], ["ごちそう"]])
        #expect(highlights.map(\.takenAt) == highlights.map(\.takenAt).sorted())
    }

    // MARK: - 月の境目（本物の保存先）

    @Test func 月の境目の記録を正しい月に入れ年もまたげる() async throws {
        let container = try DependencyContainer.inMemory()
        for iso in [
            "2026-11-30T23:59:59", "2026-12-01T00:00:00", "2026-12-31T23:59:59", "2027-01-01T00:00:00",
        ] {
            try await container.mealRepository.save(MealRecord(occurredAt: try date(iso)))
        }

        let december = try await container.getMonthlySummary.execute(
            month: try date("2026-12-31T23:59:59"), calendar: calendar
        )
        let january = try await container.getMonthlySummary.execute(
            month: try date("2027-01-15T00:00:00"), calendar: calendar
        )

        #expect(december.mealCount == 2)
        #expect(try december.month == date("2026-12-01T00:00:00"))
        #expect(january.mealCount == 1)
    }
}
