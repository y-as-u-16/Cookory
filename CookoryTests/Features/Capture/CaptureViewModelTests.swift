import Foundation
import Testing
@testable import Cookory

@MainActor
struct CaptureViewModelTests {
    private func makeViewModel(
        repository: InMemoryMealRecordRepository = InMemoryMealRecordRepository(),
        storage: InMemoryImageStorage = InMemoryImageStorage(),
        day: Date? = nil,
        calendar: Calendar = .current
    ) -> CaptureViewModel {
        CaptureViewModel(
            createMealRecord: CreateMealRecordUseCase(
                mealRepository: repository, imageStorage: storage
            ),
            day: day,
            calendar: calendar
        )
    }

    private var image: Data { Data("dummy".utf8) }

    @Test func 初期状態はidle() {
        #expect(makeViewModel().state == .idle)
    }

    @Test func 保存に成功するとsavedになる() async {
        let viewModel = makeViewModel()

        await viewModel.save(images: [image])

        #expect(viewModel.savedRecord != nil)
    }

    @Test func 保存した記録が取り出せる() async {
        let repository = InMemoryMealRecordRepository()
        let viewModel = makeViewModel(repository: repository)
        let occurredAt = Date(timeIntervalSince1970: 1_700_000_000)

        await viewModel.save(images: [image], now: occurredAt)

        #expect(viewModel.savedRecord?.occurredAt == occurredAt)
        #expect(await repository.count == 1)
    }

    @Test func 画像の保存に失敗するとfailedになる() async {
        let storage = InMemoryImageStorage()
        await storage.setError(.imageStorageFailed)
        let viewModel = makeViewModel(storage: storage)

        await viewModel.save(images: [image])

        #expect(viewModel.state == .failed(L10n.errorImageStorage))
    }

    @Test func 記録の保存に失敗するとfailedになる() async {
        let repository = InMemoryMealRecordRepository()
        await repository.setError(.persistenceFailed)
        let viewModel = makeViewModel(repository: repository)

        await viewModel.save(images: [image])

        #expect(viewModel.state == .failed(L10n.errorSave))
    }

    /// 内部表現をそのまま見せない。利用者が読んで行動できる文言にする。
    @Test func エラー文言に内部表現が出ない() async {
        let storage = InMemoryImageStorage()
        await storage.setError(.imageStorageFailed)
        let viewModel = makeViewModel(storage: storage)

        await viewModel.save(images: [image])

        guard case .failed(let message) = viewModel.state else {
            Issue.record("failed になっていません")
            return
        }
        #expect(!String(localized: message).contains("DomainError"))
        #expect(!String(localized: message).contains("imageStorageFailed"))
    }

    @Test func resetでidleに戻る() async {
        let viewModel = makeViewModel()
        await viewModel.save(images: [image])

        viewModel.reset()

        #expect(viewModel.state == .idle)
    }

    @Test func 失敗後にやり直せる() async {
        let storage = InMemoryImageStorage()
        await storage.setError(.imageStorageFailed)
        let viewModel = makeViewModel(storage: storage)
        await viewModel.save(images: [image])

        viewModel.reset()
        await storage.setError(nil)
        await viewModel.save(images: [image])

        #expect(viewModel.savedRecord != nil)
    }

    @Test func やり直すと選んだ写真をそのまま保存する() async throws {
        let storage = InMemoryImageStorage()
        storage.setError(.imageStorageFailed)
        let repository = InMemoryMealRecordRepository()
        let viewModel = makeViewModel(repository: repository, storage: storage)
        let images = [Data("1枚目".utf8), Data("2枚目".utf8)]
        let recordedAt = Date(timeIntervalSince1970: 1_700_000_000)
        await viewModel.save(images: images, now: recordedAt)

        storage.setError(nil)
        await viewModel.retry()

        let saved = try #require(viewModel.savedRecord)
        var stored: [Data] = []
        for id in saved.photoIDs { stored.append(try await storage.load(id: id)) }
        #expect(stored == images)
        #expect(saved.occurredAt == recordedAt)
        #expect(repository.count == 1)
    }

    @Test func やり直しても失敗したら何度でもやり直せる() async {
        let repository = InMemoryMealRecordRepository()
        repository.setError(.persistenceFailed)
        let viewModel = makeViewModel(repository: repository)
        await viewModel.save(images: [image])

        await viewModel.retry()
        #expect(viewModel.state == .failed(L10n.errorSave))

        repository.setError(nil)
        await viewModel.retry()
        #expect(viewModel.savedRecord != nil)
        #expect(repository.count == 1)
    }

    /// 選び直すと決めた写真が、あとから保存されない。
    @Test func 選び直すと前の写真は保存されない() async {
        let storage = InMemoryImageStorage()
        storage.setError(.imageStorageFailed)
        let viewModel = makeViewModel(storage: storage)
        await viewModel.save(images: [image])
        storage.setError(nil)

        viewModel.reset()
        await viewModel.retry()

        #expect(viewModel.state == .idle)
        #expect(storage.savedCount == 0)
    }

    @Test func 保存できたあとにやり直しても増えない() async {
        let repository = InMemoryMealRecordRepository()
        let viewModel = makeViewModel(repository: repository)
        await viewModel.save(images: [image])

        await viewModel.retry()

        #expect(repository.count == 1)
    }
}

/// カレンダーで選んだ日の記録になるかの検証。
@MainActor
struct CaptureDayTests {
    private var tokyo: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) throws -> Date {
        try #require(tokyo.date(from: DateComponents(
            year: 2026, month: month, day: day, hour: hour, minute: minute
        )))
    }

    private func savedDate(day: Date?, now: Date) async -> Date? {
        let viewModel = CaptureViewModel(
            createMealRecord: CreateMealRecordUseCase(
                mealRepository: InMemoryMealRecordRepository(), imageStorage: InMemoryImageStorage()
            ),
            day: day,
            calendar: tokyo
        )
        await viewModel.save(images: [Data("a".utf8)], now: now)
        return viewModel.savedRecord?.occurredAt
    }

    @Test func 日を選んでいなければ今の時刻になる() async throws {
        let now = try date(12, 24, 19, 30)
        #expect(await savedDate(day: nil, now: now) == now)
    }

    @Test func 今日を選んでいれば今の時刻になる() async throws {
        let now = try date(12, 24, 19, 30)
        #expect(await savedDate(day: try date(12, 24), now: now) == now)
    }

    /// 時刻は今のものを使う。同じ日に続けて記録しても、記録した順に並ぶ。
    @Test func 過去の日を選ぶとその日の記録になる() async throws {
        let saved = await savedDate(day: try date(12, 8), now: try date(12, 24, 19, 30))
        #expect(saved == (try date(12, 8, 19, 30)))
    }

    /// まだ来ていない日に料理はできない。
    @Test func 未来の日を選んでも今日の記録になる() async throws {
        let now = try date(12, 24, 19, 30)
        #expect(await savedDate(day: try date(12, 25), now: now) == now)
    }

    /// 夏時間の切り替えで存在しない時刻でも、選んだ日からずれない。
    @Test func 夏時間で存在しない時刻でも選んだ日になる() async throws {
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let changeDay = try #require(newYork.date(from: DateComponents(year: 2026, month: 3, day: 8)))
        let now = try #require(newYork.date(
            from: DateComponents(year: 2026, month: 3, day: 20, hour: 2, minute: 30)
        ))
        let viewModel = CaptureViewModel(
            createMealRecord: CreateMealRecordUseCase(
                mealRepository: InMemoryMealRecordRepository(), imageStorage: InMemoryImageStorage()
            ),
            day: changeDay,
            calendar: newYork
        )

        await viewModel.save(images: [Data("a".utf8)], now: now)

        let saved = try #require(viewModel.savedRecord?.occurredAt)
        #expect(newYork.isDate(saved, inSameDayAs: changeDay))
    }
}

/// 二重送信の検証。保存を途中で止めて、処理中の状態を観測する。
@MainActor
struct CaptureDoubleSubmitTests {
    @Test func 保存中はsavingになる() async {
        let gate = AsyncGate()
        let storage = InMemoryImageStorage()
        await storage.setGate(gate)
        let viewModel = CaptureViewModel(
            createMealRecord: CreateMealRecordUseCase(
                mealRepository: InMemoryMealRecordRepository(), imageStorage: storage
            )
        )

        let task = Task { await viewModel.save(images: [Data("a".utf8)]) }
        await Task.yield()

        #expect(viewModel.isSaving)

        await gate.open()
        await task.value
        #expect(viewModel.savedRecord != nil)
    }

    /// 連打で記録が 2 件できると、利用者は重複に気づかないまま片方だけを編集する。
    @Test func 保存中に二重送信できない() async {
        let gate = AsyncGate()
        let repository = InMemoryMealRecordRepository()
        let storage = InMemoryImageStorage()
        await storage.setGate(gate)
        let viewModel = CaptureViewModel(
            createMealRecord: CreateMealRecordUseCase(
                mealRepository: repository, imageStorage: storage
            )
        )

        let first = Task { await viewModel.save(images: [Data("a".utf8)]) }
        await Task.yield()

        // 保存中に届いた 2 回目。ガードが無いと gate で止まったまま返らないため、
        // 待ち続けずにタスクとして投げて完了を待たない。
        let second = Task { await viewModel.save(images: [Data("b".utf8)]) }
        await Task.yield()

        await gate.open()
        await first.value
        await second.value

        #expect(await repository.count == 1)
        #expect(await storage.savedCount == 1)
    }
}
