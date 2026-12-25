import Foundation
import SQLite3
import SwiftData
import Testing
@testable import Cookory

/// データベースへの書き込みが失敗したあとの状態の検証。
@MainActor
struct SwiftDataSaveFailureTests {
    @Test func 追加に失敗した記録が次の保存で書き込まれない() async throws {
        let database = try FailingDatabase()
        defer { database.remove() }
        let repository = SwiftDataMealRecordRepository(store: database.store)
        let failed = MealRecord(occurredAt: Date(), photoIDs: [UUID()])
        let retried = MealRecord(occurredAt: Date(), photoIDs: [UUID()])

        try database.reject(.insert, on: "ZMEALRECORDMODEL")
        await #expect(throws: DomainError.persistenceFailed) { try await repository.save(failed) }
        try database.acceptAll()
        try await repository.save(retried)

        #expect(try await database.reopenedMeals().map(\.id) == [retried.id])
    }

    @Test func 更新に失敗した内容が次の保存で書き込まれない() async throws {
        let database = try FailingDatabase()
        defer { database.remove() }
        let repository = SwiftDataMealRecordRepository(store: database.store)
        let meal = MealRecord(occurredAt: Date(), note: "元のメモ")
        try await repository.save(meal)

        try database.reject(.update, on: "ZMEALRECORDMODEL")
        await #expect(throws: DomainError.persistenceFailed) {
            try await repository.save(meal.edited(mealType: nil, note: "失敗したメモ", at: Date()))
        }
        try database.acceptAll()

        #expect(try await repository.find(id: meal.id)?.note == "元のメモ")
        try await repository.save(MealRecord(occurredAt: Date()))
        #expect(try await database.reopenedMeals().first { $0.id == meal.id }?.note == "元のメモ")
    }

    @Test func 続けて失敗しても捨てたContextに変更が残らず自動保存もされない() async throws {
        let database = try FailingDatabase()
        defer { database.remove() }
        var contexts: [ModelContext] = []

        try database.reject(.insert, on: "ZMEALRECORDMODEL")
        for _ in 1...3 {
            await #expect(throws: (any Error).self) {
                try await database.store.performAndSave { context in
                    contexts.append(context)
                    context.insert(MealRecordModel(from: MealRecord(occurredAt: Date())))
                }
            }
        }
        try database.acceptAll()

        #expect(contexts.count == 3)
        #expect(contexts.allSatisfy { !$0.autosaveEnabled })
        #expect(contexts.allSatisfy { !$0.hasChanges })
    }

    @Test func 途中で投げた変更も次の保存に残らない() async throws {
        let store = try SwiftDataStore.makeInMemory()
        let abandoned = MealRecord(occurredAt: Date())

        await #expect(throws: DomainError.persistenceFailed) {
            try await store.performAndSave { context in
                context.insert(MealRecordModel(from: abandoned))
                throw DomainError.persistenceFailed
            }
        }
        let repository = SwiftDataMealRecordRepository(store: store)
        try await repository.save(MealRecord(occurredAt: Date()))

        #expect(try await repository.find(id: abandoned.id) == nil)
    }
}

/// 指定した操作だけを SQLite のトリガーで失敗させられる、ディスク上のデータベース。
@MainActor
private struct FailingDatabase {
    enum Operation: String {
        case insert, update
    }

    let store: SwiftDataStore
    private let directory: URL
    private var file: URL { directory.appendingPathComponent("test.store") }

    init() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("CookoryTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = try Self.open(directory.appendingPathComponent("test.store"))
    }

    /// RAISE(ABORT) は制約違反として扱われ、CoreData が例外を返さずに処理してしまう。
    /// 計算の失敗なら、ただの書き込みエラーとして届く。
    func reject(_ operation: Operation, on table: String) throws {
        try execute("""
            CREATE TRIGGER reject_write BEFORE \(operation.rawValue) ON \(table)
            BEGIN SELECT abs(-9223372036854775807 - 1); END
            """)
    }

    func acceptAll() throws {
        try execute("DROP TRIGGER reject_write")
    }

    /// 書き込まれた内容だけを見るため、別の接続で開き直して読む。
    func reopenedMeals() async throws -> [MealRecord] {
        try await SwiftDataMealRecordRepository(store: Self.open(file)).fetchRecent(limit: 100)
    }

    func remove() {
        try? FileManager.default.removeItem(at: directory)
    }

    private static func open(_ file: URL) throws -> SwiftDataStore {
        SwiftDataStore(modelContainer: try ModelContainer(
            for: Schema(versionedSchema: SchemaV2.self),
            configurations: ModelConfiguration(url: file)
        ))
    }

    private func execute(_ sql: String) throws {
        var connection: OpaquePointer?
        defer { sqlite3_close(connection) }
        try #require(sqlite3_open(file.path, &connection) == SQLITE_OK)
        try #require(sqlite3_exec(connection, sql, nil, nil, nil) == SQLITE_OK)
    }
}
