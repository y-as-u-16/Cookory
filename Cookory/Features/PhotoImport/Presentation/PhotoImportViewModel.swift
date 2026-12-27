import Foundation
import Observation

/// 写真をまとめて選び、撮影日ごとの記録にする画面の状態。
@MainActor
@Observable
final class PhotoImportViewModel: DiscardConfirming {
    enum Phase: Equatable {
        case choosing
        case reading(done: Int, total: Int)
        case reviewing
        case saving(done: Int, total: Int)
    }

    private(set) var phase: Phase = .choosing
    private(set) var groups: [PhotoImportGroup] = []
    private(set) var alreadyRecordedCount = 0
    private(set) var unreadableCount = 0
    private(set) var errorMessage: LocalizedStringResource?
    /// 止めるよう頼まれたが、いま保存している 1 件が終わるのを待っている。
    private(set) var isStopping = false

    /// 進行中の処理の目印。止めたあとに届いた結果を捨てるために使う。
    @ObservationIgnored private var currentRun: UUID?
    @ObservationIgnored private var isCreating = false

    private let createMealRecord: CreateMealRecordUseCase
    private let photoReferenceQuery: PhotoReferenceQuery
    private let photoLimit: Int
    private let calendar: Calendar

    init(
        createMealRecord: CreateMealRecordUseCase,
        photoReferenceQuery: PhotoReferenceQuery,
        photoLimit: Int = CapturePicker.photoLimit,
        calendar: Calendar = .current
    ) {
        self.createMealRecord = createMealRecord
        self.photoReferenceQuery = photoReferenceQuery
        self.photoLimit = photoLimit
        self.calendar = calendar
    }

    var remainingCount: Int { groups.filter(\.isRemaining).count }

    var savedCount: Int {
        groups.filter { if case .saved = $0.status { true } else { false } }.count
    }

    var failedCount: Int { groups.filter { $0.isIncluded && $0.status == .failed }.count }

    var isFinished: Bool { phase == .reviewing && savedCount > 0 && remainingCount == 0 }

    var needsDiscardConfirmation: Bool {
        switch phase {
        case .choosing, .reading: false
        case .reviewing: remainingCount > 0
        case .saving: true
        }
    }

    // MARK: - 写真を読む

    func read(_ photos: [any PickedPhoto], now: Date = Date()) async {
        guard phase == .choosing, !photos.isEmpty else { return }
        let run = startRun()
        phase = .reading(done: 0, total: photos.count)
        alreadyRecordedCount = 0
        unreadableCount = 0

        let recordedIDs: Set<String>
        do {
            recordedIDs = try await photoReferenceQuery.recordedLibraryPhotoIDs()
        } catch {
            guard currentRun == run else { return }
            phase = .choosing
            errorMessage = L10n.errorLoad
            return
        }
        let newPhotos = photos.filter { !($0.libraryID.map(recordedIDs.contains) ?? false) }

        var items: [PhotoImportItem] = []
        var unreadable = 0
        for (index, photo) in newPhotos.enumerated() {
            guard currentRun == run else { return }
            phase = .reading(done: index, total: newPhotos.count)
            if let item = await item(for: photo, id: index, now: now) {
                items.append(item)
            } else {
                unreadable += 1
            }
        }
        guard currentRun == run else { return }

        alreadyRecordedCount = photos.count - newPhotos.count
        unreadableCount = unreadable
        groups = PhotoImportGroup.groups(
            from: items, now: now, calendar: calendar, photoLimit: photoLimit
        )
        phase = groups.isEmpty ? .choosing : .reviewing
    }

    private func item(for photo: any PickedPhoto, id: Int, now: Date) async -> PhotoImportItem? {
        guard let data = try? await photo.loadData(),
              let content = await PhotoImportReader.read(data, now: now, timeZone: calendar.timeZone)
        else { return nil }
        return PhotoImportItem(
            id: id, source: photo, capturedAt: content.capturedAt, thumbnail: content.thumbnail
        )
    }

    // MARK: - 確かめる

    /// 日付だけを変える。まだ来ていない日時にはしない。
    func setDate(_ date: Date, for groupID: UUID, now: Date = Date()) {
        update(groupID) { $0.dated(min(date, now)) }
    }

    func setIncluded(_ isIncluded: Bool, for groupID: UUID) {
        update(groupID) { group in
            var copy = group
            copy.isIncluded = isIncluded
            return copy
        }
    }

    // MARK: - 保存する

    /// まだ保存していない記録を 1 件ずつ保存する。1 件の失敗で残りを諦めない。
    func save() async {
        guard phase == .reviewing, remainingCount > 0 else { return }
        let run = startRun()
        phase = .saving(done: 0, total: remainingCount)

        do {
            try await excludeRecordedPhotos(run: run)
        } catch {
            guard currentRun == run else { return }
            errorMessage = L10n.errorLoad
            finishRun()
            return
        }
        guard currentRun == run else { return }

        let targets = groups.filter(\.isRemaining)
        for (index, group) in targets.enumerated() {
            phase = .saving(done: index, total: targets.count)
            await save(group, run: run)
            guard currentRun == run else { return }
        }
        finishRun()
    }

    /// 確かめている間に、別のタブで同じ写真を記録していることがある。
    private func excludeRecordedPhotos(run: UUID) async throws {
        let recordedIDs = try await photoReferenceQuery.recordedLibraryPhotoIDs()
        guard currentRun == run else { return }
        let checked = groups.map { $0.isRemaining ? $0.excluding(recordedIDs) : $0 }
        alreadyRecordedCount += groups.reduce(0) { $0 + $1.items.count }
            - checked.reduce(0) { $0 + $1.items.count }
        groups = checked.filter { !$0.items.isEmpty }
    }

    func didDiscard() { stop() }

    /// 途中でやめる。保存できた記録は残り、続きはあとから再開できる。
    func stop() {
        guard !isCreating else {
            isStopping = true
            return
        }
        finishRun()
    }

    private func save(_ group: PhotoImportGroup, run: UUID) async {
        var images: [Data] = []
        for item in group.items {
            let data = try? await item.source.loadData()
            guard currentRun == run else { return }
            // 欠けたまま保存すると、足りないことに気づけない。
            guard let data else {
                setStatus(.failed, for: group.id)
                return
            }
            images.append(data)
        }

        isCreating = true
        do {
            let meal = try await createMealRecord.execute(
                images: images,
                occurredAt: group.occurredAt,
                libraryPhotoIDs: group.items.compactMap(\.source.libraryID)
            )
            setStatus(.saved(mealID: meal.id), for: group.id)
        } catch {
            setStatus(.failed, for: group.id)
        }
        isCreating = false
        if isStopping { finishRun() }
    }

    private func setStatus(_ status: PhotoImportGroup.Status, for groupID: UUID) {
        update(groupID) { group in
            var copy = group
            copy.status = status
            return copy
        }
    }

    private func update(_ groupID: UUID, _ change: (PhotoImportGroup) -> PhotoImportGroup) {
        groups = groups.map { $0.id == groupID ? change($0) : $0 }
    }

    private func startRun() -> UUID {
        let run = UUID()
        currentRun = run
        errorMessage = nil
        return run
    }

    private func finishRun() {
        currentRun = nil
        isStopping = false
        phase = groups.isEmpty ? .choosing : .reviewing
    }
}
