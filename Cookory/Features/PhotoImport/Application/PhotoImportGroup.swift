import CoreGraphics
import Foundation

/// 取り込む写真。中身は持たず、確認に要るものだけを持つ。
struct PhotoImportItem: Identifiable, Sendable {
    let id: Int
    let source: any PickedPhoto
    let capturedAt: Date?
    let thumbnail: CGImage?
}

/// 1 件の記録にまとめる写真。
struct PhotoImportGroup: Identifiable, Sendable {
    enum Status: Equatable, Sendable {
        case waiting
        case saved(mealID: UUID)
        case failed
    }

    let id: UUID
    private(set) var items: [PhotoImportItem]
    private(set) var occurredAt: Date
    /// 撮影日が分からず、仮の日付を入れているか。
    private(set) var isDateUnknown: Bool
    var isIncluded = true
    var status = Status.waiting

    init(items: [PhotoImportItem], occurredAt: Date, isDateUnknown: Bool) {
        id = UUID()
        self.items = items
        self.occurredAt = occurredAt
        self.isDateUnknown = isDateUnknown
    }

    var isRemaining: Bool {
        if case .saved = status { return false }
        return isIncluded
    }

    func excluding(_ libraryIDs: Set<String>) -> PhotoImportGroup {
        var copy = self
        copy.items = items.filter { !($0.source.libraryID.map(libraryIDs.contains) ?? false) }
        return copy
    }

    func dated(_ date: Date) -> PhotoImportGroup {
        var copy = self
        copy.occurredAt = date
        copy.isDateUnknown = false
        return copy
    }
}

extension PhotoImportGroup {
    /// 撮影日ごとに分け、古い日から並べる。撮影日の無い写真は最後に、`now` の日付で置く。
    static func groups(
        from items: [PhotoImportItem], now: Date, calendar: Calendar, photoLimit: Int
    ) -> [PhotoImportGroup] {
        let dated = items
            .compactMap { item in item.capturedAt.map { (date: $0, item: item) } }
            .sorted { ($0.date, $0.item.id) < ($1.date, $1.item.id) }
        let byDay = Dictionary(grouping: dated) { calendar.startOfDay(for: $0.date) }

        let datedGroups = byDay.keys.sorted().flatMap { day in
            chunks(of: byDay[day] ?? [], size: photoLimit).map { photos in
                PhotoImportGroup(
                    items: photos.map(\.item), occurredAt: photos[0].date, isDateUnknown: false
                )
            }
        }
        let undatedGroups = chunks(of: items.filter { $0.capturedAt == nil }, size: photoLimit)
            .map { PhotoImportGroup(items: $0, occurredAt: now, isDateUnknown: true) }
        return datedGroups + undatedGroups
    }

    private static func chunks<T>(of elements: [T], size: Int) -> [[T]] {
        stride(from: 0, to: elements.count, by: size).map {
            Array(elements[$0..<min($0 + size, elements.count)])
        }
    }
}
