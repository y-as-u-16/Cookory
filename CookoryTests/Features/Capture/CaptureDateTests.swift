import Foundation
import Testing
@testable import Cookory

/// 選んだ写真の撮影日が、記録の日付になること。
@MainActor
struct CaptureDateTests {
    private let repository = InMemoryMealRecordRepository()
    private let storage = InMemoryImageStorage()
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }()

    private func date(_ iso: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: "\(iso)+09:00"))
    }

    private func makeViewModel(day: Date? = nil) -> CaptureViewModel {
        CaptureViewModel(
            createMealRecord: CreateMealRecordUseCase(mealRepository: repository, imageStorage: storage),
            day: day, calendar: calendar
        )
    }

    private func photo(_ takenAt: String?, id: String? = nil) -> StubPickedPhoto {
        StubPickedPhoto(id, data: TestPhoto.jpeg(takenAt: takenAt))
    }

    @Test func 昨日撮った写真は昨日の記録になる() async throws {
        let viewModel = makeViewModel()

        await viewModel.save(
            photos: [photo("2026:09:19 19:10:00"), photo("2026:09:19 19:05:00")],
            now: try date("2026-09-20T08:00:00")
        )

        #expect(try viewModel.savedRecord?.occurredAt == date("2026-09-19T19:05:00"))
        #expect(viewModel.savedRecord?.photoIDs.count == 2)
    }

    @Test(arguments: [nil, "2027:01:01 10:00:00", "0000:00:00 00:00:00"])
    func 撮影日が無いか未来なら今の日時になる(takenAt: String?) async throws {
        let now = try date("2026-09-20T08:00:00")
        let viewModel = makeViewModel()

        await viewModel.save(photos: [photo(takenAt)], now: now)

        #expect(viewModel.savedRecord?.occurredAt == now)
    }

    @Test func 撮影日の無い写真が混ざってもほかの写真の日になる() async throws {
        let viewModel = makeViewModel()

        await viewModel.save(
            photos: [photo(nil), photo("2026:09:19 19:10:00")], now: try date("2026-09-20T08:00:00")
        )

        #expect(try viewModel.savedRecord?.occurredAt == date("2026-09-19T19:10:00"))
    }

    // MARK: - カレンダーで選んだ日

    @Test func 選んだ日を優先しその日の写真があれば時刻を使う() async throws {
        let viewModel = makeViewModel(day: try date("2026-09-10T00:00:00"))

        await viewModel.save(
            photos: [photo("2026:09:12 12:00:00"), photo("2026:09:10 18:45:00")],
            now: try date("2026-09-20T08:00:00")
        )

        #expect(try viewModel.savedRecord?.occurredAt == date("2026-09-10T18:45:00"))
    }

    @Test func 選んだ日の写真が無ければ選んだ日と今の時刻になる() async throws {
        let viewModel = makeViewModel(day: try date("2026-09-10T00:00:00"))

        await viewModel.save(
            photos: [photo("2026:09:12 12:00:00")], now: try date("2026-09-20T08:00:00")
        )

        #expect(try viewModel.savedRecord?.occurredAt == date("2026-09-10T08:00:00"))
    }

    // MARK: - 日付が分かれたとき

    @Test func 日をまたぐ写真は保存せずに選んでもらう() async throws {
        let viewModel = makeViewModel()

        await viewModel.save(
            photos: [photo("2026:09:18 23:59:59"), photo("2026:09:19 00:00:00")],
            now: try date("2026-09-20T08:00:00")
        )

        #expect(viewModel.state == .choosingDates)
        #expect(repository.count == 0)
    }

    @Test func まとめると一番早い日の1件になる() async throws {
        let viewModel = makeViewModel()
        await viewModel.save(
            photos: [photo("2026:09:19 12:00:00"), photo("2026:09:18 12:00:00")],
            now: try date("2026-09-20T08:00:00")
        )

        await viewModel.saveTogether()

        #expect(try viewModel.savedRecord?.occurredAt == date("2026-09-18T12:00:00"))
        #expect(repository.count == 1)
    }

    @Test func やめると何も保存しない() async throws {
        let viewModel = makeViewModel()
        await viewModel.save(
            photos: [photo("2026:09:19 12:00:00"), photo("2026:09:18 12:00:00")],
            now: try date("2026-09-20T08:00:00")
        )

        viewModel.cancelDateChoice()
        await viewModel.saveTogether()

        #expect(viewModel.state == .idle)
        #expect(repository.count == 0)
    }

    @Test func まとめる保存に失敗してもやり直せる() async throws {
        let viewModel = makeViewModel()
        await viewModel.save(
            photos: [photo("2026:09:19 12:00:00"), photo("2026:09:18 12:00:00")],
            now: try date("2026-09-20T08:00:00")
        )
        repository.setError(.persistenceFailed)
        await viewModel.saveTogether()
        #expect(viewModel.state == .failed(L10n.errorSave))

        repository.setError(nil)
        await viewModel.retry()

        #expect(try viewModel.savedRecord?.occurredAt == date("2026-09-18T12:00:00"))
    }

    // MARK: - 写真の中身

    @Test func 読めない写真は飛ばす() async throws {
        let viewModel = makeViewModel()

        await viewModel.save(photos: [StubPickedPhoto(data: nil), photo(nil)])

        #expect(viewModel.savedRecord?.photoIDs.count == 1)
    }

    /// 黙って元に戻すと、記録されたと思い込む。
    @Test func 全部読めなければ伝えて同じ写真でやり直せる() async throws {
        let unreadable = StubPickedPhoto(data: nil)
        let now = try date("2026-09-20T08:00:00")
        let viewModel = makeViewModel()
        await viewModel.save(photos: [unreadable], now: now)
        #expect(viewModel.state == .failed(L10n.captureUnreadable))
        #expect(repository.count == 0)

        unreadable.data = TestPhoto.jpeg()
        await viewModel.retry()

        #expect(viewModel.savedRecord?.occurredAt == now)
        #expect(repository.count == 1)
    }

    /// iCloud からの読み込みは長く、その間に「やり直す」が続けて届くことがある。
    @Test func 読み込み中に続けて保存しても1件しかできない() async {
        let gate = AsyncGate()
        let slow = photo(nil)
        slow.gate = gate
        let viewModel = makeViewModel()

        let first = Task { await viewModel.save(photos: [slow]) }
        while !slow.isWaiting { await Task.yield() }
        let second = Task { await viewModel.save(photos: [slow]) }
        await Task.yield()
        await gate.open()
        await first.value
        await second.value

        #expect(slow.loadCount == 1)
        #expect(repository.count == 1)
    }

    @Test func 元の写真の識別子を記録に残す() async throws {
        let viewModel = makeViewModel()

        await viewModel.save(photos: [
            photo(nil, id: "A"), photo(nil), StubPickedPhoto("読めない", data: nil),
        ])

        #expect(viewModel.savedRecord?.libraryPhotoIDs == ["A"])
    }
}
