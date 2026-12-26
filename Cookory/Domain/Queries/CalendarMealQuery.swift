import Foundation

/// カレンダー表示専用の読み取り。
///
/// 「その月の日別サムネイル」は画面都合の集計で、MealRecordRepository に足すと
/// 集約の窓口が画面のために肥大化する。Query として分離する（ARCHITECTURE.md #19-22）。
protocol CalendarMealQuery: Sendable {
    /// その日時を含む月の日別サマリーを返す。記録のある日だけを含む。
    ///
    /// - Parameter calendar: 月の境界判定に使う。タイムゾーンを明示するために受け取る。
    func daySummaries(inMonthOf date: Date, calendar: Calendar) async throws -> [CalendarDaySummary]

    /// 指定した日の記録を返す。
    func meals(on date: Date, calendar: Calendar) async throws -> [CalendarMeal]

    /// その日時を含む月の記録を新しい順に返す。
    func meals(inMonthOf date: Date, calendar: Calendar) async throws -> [CalendarMeal]
}

/// 一覧に出す 1 件。何を作った日かは料理名でしか分からないため、
/// 記録本体と一緒に返す。
struct CalendarMeal: Equatable, Sendable, Identifiable {
    let meal: MealRecord
    let dishNames: [String]

    var id: UUID { meal.id }
}

/// カレンダーの 1 マス分。
struct CalendarDaySummary: Equatable, Sendable, Identifiable {
    /// その日の始まり。カレンダーの basis となるタイムゾーンで切り出す。
    let date: Date
    let mealCount: Int
    let thumbnailID: UUID?

    var id: Date { date }
}
