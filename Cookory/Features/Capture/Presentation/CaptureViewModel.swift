import Foundation
import Observation

/// 撮影した写真を保存する画面の状態。
///
/// UseCase を呼ぶだけで、Repository や SwiftData には触れない（ARCHITECTURE.md #28）。
@MainActor
@Observable
final class CaptureViewModel {
    enum State: Equatable {
        case idle
        case saving
        /// 撮影日の違う写真が混ざっている。分けるか、まとめるかを利用者が選ぶ。
        case choosingDates
        case saved(MealRecord)
        case failed(LocalizedStringResource)
    }

    private struct Attempt {
        let images: [Data]
        let occurredAt: Date
        var libraryPhotoIDs: [String] = []
    }

    private enum FailedStep {
        case reading([any PickedPhoto], now: Date)
        case saving(Attempt)
    }

    private struct LoadedPhoto {
        let data: Data
        let libraryID: String?
        let capturedAt: Date?
    }

    private(set) var state: State = .idle

    /// 失敗したところ。同じ写真でやり直すために残す。
    @ObservationIgnored private var failedStep: FailedStep?

    /// 日付の選び方を待っている写真。
    @ObservationIgnored private var undecidedAttempt: Attempt?

    private let createMealRecord: CreateMealRecordUseCase
    private let day: Date?
    private let calendar: Calendar

    /// - Parameter day: 記録する日。nil なら今日の記録にする。
    init(createMealRecord: CreateMealRecordUseCase, day: Date? = nil, calendar: Calendar = .current) {
        self.createMealRecord = createMealRecord
        self.day = day
        self.calendar = calendar
    }

    var isSaving: Bool { state == .saving }

    /// 保存された記録。入力画面はこれを受け取って料理名などを足す。
    var savedRecord: MealRecord? {
        guard case .saved(let meal) = state else { return nil }
        return meal
    }

    func save(images: [Data], now: Date = Date()) async {
        await save(Attempt(images: images, occurredAt: occurredAt(now: now)))
    }

    /// 写真ライブラリで選んだ写真を、撮影日の記録として保存する。
    func save(photos: [any PickedPhoto], now: Date = Date()) async {
        guard !isSaving else { return }
        state = .saving
        let loaded = await load(photos, now: now)
        guard !loaded.isEmpty else {
            failedStep = .reading(photos, now: now)
            state = .failed(L10n.captureUnreadable)
            return
        }

        let dates = loaded.compactMap(\.capturedAt)
        let attempt = Attempt(
            images: loaded.map(\.data),
            occurredAt: occurredAt(capturedAt: dates, now: now),
            libraryPhotoIDs: loaded.compactMap(\.libraryID)
        )
        if day == nil, Set(dates.map(calendar.startOfDay)).count > 1 {
            undecidedAttempt = attempt
            state = .choosingDates
        } else {
            state = .idle
            await save(attempt)
        }
    }

    /// 撮影日の違う写真を、一番早い日の 1 つの記録にまとめる。
    func saveTogether() async {
        guard let undecidedAttempt else { return }
        self.undecidedAttempt = nil
        await save(undecidedAttempt)
    }

    /// 失敗したところから、同じ写真と日時でもう一度行う。
    func retry() async {
        switch failedStep {
        case .reading(let photos, let now): await save(photos: photos, now: now)
        case .saving(let attempt): await save(attempt)
        case nil: break
        }
    }

    /// 日付の分け方を選ばずに終える。
    func cancelDateChoice() {
        undecidedAttempt = nil
        state = .idle
    }

    private func save(_ attempt: Attempt) async {
        // 二重送信を防ぐ。保存ボタンの連打で記録が 2 件できると、
        // 利用者は重複に気づかないまま片方だけを編集することになる。
        guard !isSaving else { return }

        state = .saving
        do {
            let meal = try await createMealRecord.execute(
                images: attempt.images, occurredAt: attempt.occurredAt,
                libraryPhotoIDs: attempt.libraryPhotoIDs
            )
            failedStep = nil
            state = .saved(meal)
        } catch {
            failedStep = .saving(attempt)
            state = .failed(Self.message(for: error))
        }
    }

    /// 読めない写真は飛ばす。残りだけでも記録は成り立つ。
    private func load(_ photos: [any PickedPhoto], now: Date) async -> [LoadedPhoto] {
        var loaded: [LoadedPhoto] = []
        for photo in photos {
            guard let data = try? await photo.loadData() else { continue }
            loaded.append(LoadedPhoto(
                data: data,
                libraryID: photo.libraryID,
                capturedAt: PhotoCaptureDateReader.captureDate(
                    in: data, now: now, timeZone: calendar.timeZone
                )
            ))
        }
        return loaded
    }

    /// カレンダーで選んだ日を優先し、その日に撮った写真があれば時刻だけを使う。
    private func occurredAt(capturedAt dates: [Date], now: Date) -> Date {
        guard day != nil else { return dates.min() ?? now }
        let chosen = occurredAt(now: now)
        return dates.filter { calendar.isDate($0, inSameDayAs: chosen) }.min() ?? chosen
    }

    /// 過去の日には今の時刻を組み合わせる。同じ日に続けて記録したとき、
    /// 記録した順に並ぶ。まだ来ていない日は今日として扱う。
    private func occurredAt(now: Date) -> Date {
        guard let day, day < calendar.startOfDay(for: now) else { return now }
        let time = calendar.dateComponents([.hour, .minute, .second], from: now)
        return calendar.date(
            bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: time.second ?? 0, of: day
        ) ?? day
    }

    /// DomainError を利用者向けの文言に翻訳する。
    /// エラーの内部表現をそのまま見せない（ARCHITECTURE.md #61）。
    private static func message(for error: Error) -> LocalizedStringResource {
        guard let domainError = error as? DomainError else {
            return L10n.errorSave
        }
        switch domainError {
        case .imageStorageFailed:
            return L10n.errorImageStorage
        case .persistenceFailed, .dishAlreadyInMeal, .duplicateDishName:
            return L10n.errorSave
        case .invalidInput:
            return L10n.errorNoPhoto
        case .notFound:
            return L10n.errorNotFound
        }
    }
}
