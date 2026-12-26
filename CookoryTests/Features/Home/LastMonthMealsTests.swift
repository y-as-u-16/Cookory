import Foundation
import Testing
@testable import Cookory

/// ホームの「先月の今ごろ」。
@MainActor
struct LastMonthMealsTests {
    private let meals = InMemoryMealRecordRepository()
    private let dishes = InMemoryDishRepository()
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }()

    private func date(_ iso: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: "\(iso)+09:00"))
    }

    private func save(_ isos: [String]) async throws {
        for iso in isos { try await meals.save(MealRecord(occurredAt: try date(iso))) }
    }

    private func lastMonth(now: String) async throws -> [Date] {
        try await GetHomeContentUseCase(mealRepository: meals, dishRepository: dishes)
            .execute(now: try date(now), calendar: calendar)
            .lastMonthMeals.map(\.meal.occurredAt)
    }

    @Test func 前後3日だけを新しい順に出す() async throws {
        try await save([
            "2026-09-19T12:00:00", "2026-08-16T23:59:59", "2026-08-17T00:00:00",
            "2026-08-23T23:59:59", "2026-08-24T00:00:00",
        ])

        let dates = try await lastMonth(now: "2026-09-20T08:00:00")

        #expect(try dates == [date("2026-08-23T23:59:59"), date("2026-08-17T00:00:00")])
    }

    @Test func 該当が無ければ空になる() async throws {
        try await save(["2026-09-19T12:00:00", "2026-08-01T12:00:00"])

        #expect(try await lastMonth(now: "2026-09-20T08:00:00").isEmpty)
    }

    /// 3 月 31 日の 1 か月前は 2 月の末日とみなす。
    @Test func 短い月の前は末日の前後を出す() async throws {
        try await save([
            "2026-03-31T07:00:00", "2026-02-24T23:59:59", "2026-02-25T00:00:00", "2026-03-03T23:00:00",
        ])

        let dates = try await lastMonth(now: "2026-03-31T08:00:00")

        #expect(try dates == [date("2026-03-03T23:00:00"), date("2026-02-25T00:00:00")])
    }

    @Test func 年をまたいで前の年の12月を出す() async throws {
        try await save(["2027-01-10T07:00:00", "2026-12-10T19:00:00"])

        #expect(try await lastMonth(now: "2027-01-10T08:00:00") == [date("2026-12-10T19:00:00")])
    }

    /// 1 件しか無いのに、上の大きな写真と同じものが並ぶのを防ぐ。
    @Test func 最新の一皿と同じ記録は出さない() async throws {
        try await save(["2026-08-20T12:00:00"])

        #expect(try await lastMonth(now: "2026-09-20T08:00:00").isEmpty)
    }

    @Test func 多すぎるときは今日に近いものを選ぶ() async throws {
        try await save((0..<20).map { "2026-08-23T\(String(format: "%02d", $0)):00:00" })
        try await save(["2026-08-20T12:00:00", "2026-09-19T12:00:00"])

        let dates = try await lastMonth(now: "2026-09-20T12:00:00")

        #expect(dates.count == GetHomeContentUseCase.lastMonthMealLimit)
        #expect(try dates.last == date("2026-08-20T12:00:00"))
        #expect(dates == dates.sorted(by: >))
    }

    @Test func 最新の一皿を除いても上限まで出す() async throws {
        try await save((0..<11).map { "2026-08-20T\(String(format: "%02d", $0)):00:00" })

        #expect(try await lastMonth(now: "2026-09-20T12:00:00").count == GetHomeContentUseCase.lastMonthMealLimit)
    }
}
