import Foundation

/// 1 か月分の料理のふり返り。
struct MonthlySummary: Equatable, Sendable {
    /// その月の 1 日。
    let month: Date
    let mealCount: Int
    let dayCount: Int
    let dishCount: Int
    let topDish: TopDish?
    /// 記録ごとに 1 枚。古い順。
    let photos: [MonthlyPhoto]

    struct TopDish: Equatable, Sendable {
        let name: String
        let count: Int
    }
}

struct MonthlyPhoto: Equatable, Sendable, Identifiable {
    let photoID: UUID
    let mealID: UUID
    let takenAt: Date
    let dishNames: [String]

    var id: UUID { mealID }
}

extension MonthlySummary {
    init(month: Date, meals: [CalendarMeal], calendar: Calendar) {
        let ordered = meals.sorted { $0.meal.occurredAt < $1.meal.occurredAt }
        self.month = month
        mealCount = ordered.count
        dayCount = Set(ordered.map { calendar.startOfDay(for: $0.meal.occurredAt) }).count
        dishCount = Set(ordered.flatMap(\.dishNames)).count
        topDish = Self.topDish(in: ordered)
        photos = ordered.compactMap { entry in
            entry.meal.photoIDs.first.map {
                MonthlyPhoto(
                    photoID: $0, mealID: entry.id,
                    takenAt: entry.meal.occurredAt, dishNames: entry.dishNames
                )
            }
        }
    }

    /// 1 回ずつなら「一番」は決まらないので出さない。同じ回数なら、最近作ったほうを選ぶ。
    private static func topDish(in ordered: [CalendarMeal]) -> TopDish? {
        var counts: [String: Int] = [:]
        var lastIndex: [String: Int] = [:]
        for (index, name) in ordered.flatMap(\.dishNames).enumerated() {
            counts[name, default: 0] += 1
            lastIndex[name] = index
        }
        return counts
            .max { ($0.value, lastIndex[$0.key] ?? 0) < ($1.value, lastIndex[$1.key] ?? 0) }
            .flatMap { $0.value > 1 ? TopDish(name: $0.key, count: $0.value) : nil }
    }

    /// 共有する画像に載せる写真。同じ料理ばかりにならないよう、まだ出ていない料理を先に選ぶ。
    func highlights(limit: Int) -> [MonthlyPhoto] {
        var shownNames: Set<String> = []
        var fresh: [MonthlyPhoto] = []
        var rest: [MonthlyPhoto] = []
        for photo in photos {
            if photo.dishNames.contains(where: { !shownNames.contains($0) }) {
                shownNames.formUnion(photo.dishNames)
                fresh.append(photo)
            } else {
                rest.append(photo)
            }
        }
        let chosen = Set((fresh + rest).prefix(limit).map(\.id))
        return photos.filter { chosen.contains($0.id) }
    }
}
