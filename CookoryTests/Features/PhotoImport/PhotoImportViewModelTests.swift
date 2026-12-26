import Foundation
import Testing
@testable import Cookory

@MainActor
struct PhotoImportViewModelTests {
    private let repository = InMemoryMealRecordRepository()
    private let storage = InMemoryImageStorage()
    private let query = StubPhotoReferenceQuery()
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }()

    private func date(_ iso: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: "\(iso)+09:00"))
    }

    private var now: Date { get throws { try date("2026-09-20T08:00:00") } }

    private func makeViewModel() -> PhotoImportViewModel {
        PhotoImportViewModel(
            createMealRecord: CreateMealRecordUseCase(mealRepository: repository, imageStorage: storage),
            photoReferenceQuery: query, photoLimit: 10, calendar: calendar
        )
    }

    private func photo(_ takenAt: String?, id: String? = nil) -> StubPickedPhoto {
        StubPickedPhoto(id, data: TestPhoto.jpeg(takenAt: takenAt))
    }

    private func threeDays() -> [StubPickedPhoto] {
        [
            photo("2026:08:03 19:00:00", id: "C"), photo("2026:08:01 19:00:00", id: "A"),
            photo("2026:08:02 19:00:00", id: "B"), photo("2026:08:01 12:00:00", id: "A2"),
        ]
    }

    private func waitUntil(_ condition: () -> Bool) async {
        while !condition() { await Task.yield() }
    }

    // MARK: - 分け方

    @Test func 撮影日ごとに古い順で分け一番早い時刻を使う() async throws {
        let viewModel = makeViewModel()

        await viewModel.read(threeDays(), now: try now)

        #expect(viewModel.phase == .reviewing)
        #expect(viewModel.groups.map(\.items.count) == [2, 1, 1])
        #expect(try viewModel.groups.map(\.occurredAt) == [
            date("2026-08-01T12:00:00"), date("2026-08-02T19:00:00"), date("2026-08-03T19:00:00"),
        ])
        #expect(repository.count == 0)
    }

    @Test func 撮影日の分からない写真は最後に今日の日付で分かれる() async throws {
        let viewModel = makeViewModel()

        await viewModel.read(
            [photo(nil), photo("2027:01:01 00:00:00"), photo("2026:08:01 12:00:00")], now: try now
        )

        #expect(viewModel.groups.map(\.isDateUnknown) == [false, true])
        #expect(viewModel.groups.last?.items.count == 2)
        #expect(try viewModel.groups.last?.occurredAt == now)
    }

    @Test func 同じ日が10枚を超えると記録を分ける() async throws {
        let photos = (0..<23).map { photo("2026:08:01 12:\(String(format: "%02d", $0)):00") }
        let viewModel = makeViewModel()

        await viewModel.read(photos, now: try now)
        await viewModel.save()

        #expect(viewModel.groups.map(\.items.count) == [10, 10, 3])
        #expect(repository.count == 3)
        #expect(storage.savedCount == 23)
    }

    @Test func 撮影日の分からない写真も10枚ごとに分ける() async throws {
        let viewModel = makeViewModel()

        await viewModel.read((0..<23).map { _ in photo(nil) }, now: try now)

        #expect(viewModel.groups.map(\.items.count) == [10, 10, 3])
        #expect(viewModel.groups.allSatisfy { $0.isDateUnknown })
    }

    @Test func 読めない写真は数だけ知らせる() async throws {
        let viewModel = makeViewModel()

        await viewModel.read(
            [StubPickedPhoto(data: nil), StubPickedPhoto(data: Data("x".utf8)), photo(nil)],
            now: try now
        )

        #expect(viewModel.unreadableCount == 2)
        #expect(viewModel.groups.count == 1)
    }

    @Test func すべて読めなければ選ぶ画面に戻る() async throws {
        let viewModel = makeViewModel()

        await viewModel.read([StubPickedPhoto(data: nil)], now: try now)

        #expect(viewModel.phase == .choosing)
        #expect(viewModel.unreadableCount == 1)
        #expect(!viewModel.needsDiscardConfirmation)
    }

    // MARK: - 二重に取り込まない

    @Test func 記録済みの写真は読まずに除く() async throws {
        query.libraryIDs = ["A", "A2", "B"]
        let photos = threeDays()
        let viewModel = makeViewModel()

        await viewModel.read(photos, now: try now)

        #expect(viewModel.alreadyRecordedCount == 3)
        #expect(viewModel.groups.count == 1)
        #expect(photos.map(\.loadCount) == [1, 0, 0, 0])
    }

    @Test func 記録済みか確かめられなければ取り込まない() async throws {
        query.error = .persistenceFailed
        let viewModel = makeViewModel()

        await viewModel.read(threeDays(), now: try now)

        #expect(viewModel.phase == .choosing)
        #expect(viewModel.errorMessage?.key == L10n.errorLoad.key)
    }

    @Test func 本物の保存先でもう一度選ぶとすべて記録済みになる() async throws {
        let container = try DependencyContainer.inMemory()
        func make() -> PhotoImportViewModel {
            PhotoImportViewModel(
                createMealRecord: container.createMealRecord,
                photoReferenceQuery: container.photoReferenceQuery, calendar: calendar
            )
        }
        let first = make()
        await first.read(threeDays(), now: try now)
        await first.save()

        let second = make()
        await second.read(threeDays(), now: try now)

        #expect(second.alreadyRecordedCount == 4)
        #expect(second.phase == .choosing)
        #expect(try await container.mealRepository.count() == 3)
    }

    @Test func 確かめている間に別の所で記録した写真は除いて保存する() async throws {
        let viewModel = makeViewModel()
        await viewModel.read(threeDays(), now: try now)
        query.libraryIDs = ["A", "B"]

        await viewModel.save()

        #expect(viewModel.alreadyRecordedCount == 2)
        #expect(viewModel.groups.map(\.items.count) == [1, 1])
        #expect(repository.count == 2)
        #expect(viewModel.isFinished)
    }

    @Test func すべて別の所で記録済みなら選ぶ画面に戻る() async throws {
        let viewModel = makeViewModel()
        await viewModel.read(threeDays(), now: try now)
        query.libraryIDs = ["A", "A2", "B", "C"]

        await viewModel.save()

        #expect(repository.count == 0)
        #expect(viewModel.phase == .choosing)
    }

    @Test func 保存の直前に確かめられなければ保存せずやり直せる() async throws {
        let viewModel = makeViewModel()
        await viewModel.read(threeDays(), now: try now)
        query.error = .persistenceFailed

        await viewModel.save()
        #expect(repository.count == 0)
        #expect(viewModel.phase == .reviewing)
        #expect(viewModel.errorMessage?.key == L10n.errorLoad.key)

        query.error = nil
        await viewModel.save()
        #expect(repository.count == 3)
    }

    // MARK: - 確かめて直す

    @Test func 直した日付で保存し未来の日付にはしない() async throws {
        let viewModel = makeViewModel()
        await viewModel.read([photo(nil), photo("2026:08:01 12:00:00")], now: try now)

        viewModel.setDate(try date("2026-07-07T18:00:00"), for: viewModel.groups[1].id, now: try now)
        viewModel.setDate(try date("2026-12-31T00:00:00"), for: viewModel.groups[0].id, now: try now)
        await viewModel.save()

        let saved = try await repository.fetchRecent(limit: 10).map(\.occurredAt)
        #expect(try saved == [now, date("2026-07-07T18:00:00")])
        #expect(viewModel.groups.allSatisfy { !$0.isDateUnknown })
    }

    @Test func 外した記録は保存せず戻せばあとから保存できる() async throws {
        let viewModel = makeViewModel()
        await viewModel.read(threeDays(), now: try now)
        let excluded = viewModel.groups[1].id

        viewModel.setIncluded(false, for: excluded)
        await viewModel.save()
        #expect(repository.count == 2)
        #expect(viewModel.isFinished)
        #expect(!viewModel.needsDiscardConfirmation)

        viewModel.setIncluded(true, for: excluded)
        await viewModel.save()
        #expect(repository.count == 3)
    }

    // MARK: - 失敗と中止

    @Test func 失敗した分だけやり直せて二重にならない() async throws {
        let photos = threeDays()
        let viewModel = makeViewModel()
        await viewModel.read(photos, now: try now)
        let broken = photos[2].data
        photos[2].data = nil

        await viewModel.save()

        #expect(repository.count == 2)
        #expect(viewModel.groups.map { $0.status == .failed } == [false, true, false])
        #expect(viewModel.remainingCount == 1)
        #expect(viewModel.failedCount == 1)
        #expect(viewModel.needsDiscardConfirmation)

        photos[2].data = broken
        await viewModel.save()

        #expect(repository.count == 3)
        #expect(storage.savedCount == 4)
        #expect(viewModel.isFinished)
    }

    @Test func 保存先が壊れていても画像を残さず全部を失敗にする() async throws {
        let viewModel = makeViewModel()
        await viewModel.read(threeDays(), now: try now)
        repository.setError(.persistenceFailed)

        await viewModel.save()

        #expect(viewModel.groups.allSatisfy { $0.status == .failed })
        #expect(storage.savedCount == 0)
        #expect(viewModel.phase == .reviewing)
    }

    @Test func 読んでいる途中でやめると選ぶ画面に戻り後から届いても変わらない() async throws {
        let photos = threeDays()
        let gate = AsyncGate()
        photos[1].gate = gate
        let viewModel = makeViewModel()
        let start = try now
        let reading = Task { await viewModel.read(photos, now: start) }
        await waitUntil { photos[1].isWaiting }

        viewModel.stop()
        #expect(viewModel.phase == .choosing)

        await gate.open()
        await reading.value
        #expect(viewModel.phase == .choosing)
        #expect(viewModel.groups.isEmpty)
    }

    @Test func 写真を読み直している間にやめるとその記録は作らない() async throws {
        let photos = threeDays()
        let viewModel = makeViewModel()
        await viewModel.read(photos, now: try now)
        let gate = AsyncGate()
        photos[2].gate = gate
        let saving = Task { await viewModel.save() }
        await waitUntil { photos[2].isWaiting }

        viewModel.stop()
        #expect(viewModel.phase == .reviewing)
        await gate.open()
        await saving.value

        #expect(repository.count == 1)
        #expect(viewModel.savedCount == 1)
        #expect(viewModel.remainingCount == 2)

        photos[2].gate = nil
        await viewModel.save()
        #expect(repository.count == 3)
    }

    @Test func 保存中にやめるとその1件を終えてから止まる() async throws {
        let viewModel = makeViewModel()
        await viewModel.read(threeDays(), now: try now)
        let gate = AsyncGate()
        storage.setGate(gate)
        let saving = Task { await viewModel.save() }
        await waitUntil { storage.isWaiting }

        viewModel.didDiscard()
        #expect(viewModel.isStopping)
        await gate.open()
        await saving.value

        #expect(repository.count == 1)
        #expect(viewModel.savedCount == 1)
        #expect(viewModel.phase == .reviewing)
        #expect(!viewModel.isStopping)
    }

    @Test func 保存している間に重ねて押しても1回しか動かない() async throws {
        let viewModel = makeViewModel()
        await viewModel.read(threeDays(), now: try now)

        async let first: Void = viewModel.save()
        async let second: Void = viewModel.save()
        _ = await (first, second)

        #expect(repository.count == 3)
    }
}
