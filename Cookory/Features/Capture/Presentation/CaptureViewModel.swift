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
        case saved(MealRecord)
        case failed(LocalizedStringResource)
    }

    private struct Attempt {
        let images: [Data]
        let occurredAt: Date
    }

    private(set) var state: State = .idle

    /// 保存できなかった写真。撮影した写真はここにしか無い。
    @ObservationIgnored private var failedAttempt: Attempt?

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

    /// 失敗した保存を、同じ写真と日時でもう一度行う。
    func retry() async {
        guard let failedAttempt else { return }
        await save(failedAttempt)
    }

    /// 写真を選ぶところからやり直す。
    func reset() {
        failedAttempt = nil
        state = .idle
    }

    private func save(_ attempt: Attempt) async {
        // 二重送信を防ぐ。保存ボタンの連打で記録が 2 件できると、
        // 利用者は重複に気づかないまま片方だけを編集することになる。
        guard !isSaving else { return }

        state = .saving
        do {
            let meal = try await createMealRecord.execute(
                images: attempt.images, occurredAt: attempt.occurredAt
            )
            failedAttempt = nil
            state = .saved(meal)
        } catch {
            failedAttempt = attempt
            state = .failed(Self.message(for: error))
        }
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
        case .persistenceFailed:
            return L10n.errorSave
        case .invalidInput(let reason):
            return LocalizedStringResource(stringLiteral: reason)
        case .notFound:
            return L10n.errorNotFound
        }
    }
}
