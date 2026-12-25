import Foundation
import SwiftData

/// ModelContext へのアクセスを直列化する。
///
/// ModelContext は Sendable ではないため、複数の Task から触ると壊れる。
/// @ModelActor が専用の Executor 上に Context を閉じ込め、外からは await 越しに
/// しか触れないようにする。Repository はすべてこの Store を経由する。
@ModelActor
actor SwiftDataStore {
    /// 保存に失敗したあとに使う、作り直した Context。
    private var renewedContext: ModelContext?

    private var currentContext: ModelContext { renewedContext ?? modelContext }

    /// アプリ本体用。ディスクに永続化する。
    static func makePersistent(at url: URL? = nil) throws -> SwiftDataStore {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: CookoryMigrationPlan.self,
            configurations: url.map { ModelConfiguration(schema: schema, url: $0) }
                ?? ModelConfiguration(isStoredInMemoryOnly: false)
        )
        try ModelContext(container).numberUnnumberedDishes()
        return SwiftDataStore(modelContainer: container)
    }

    /// テストとプレビュー用。プロセス終了で消える。
    static func makeInMemory() throws -> SwiftDataStore {
        let container = try ModelContainer(
            for: Schema(versionedSchema: SchemaV1.self),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return SwiftDataStore(modelContainer: container)
    }

    /// Context を使う処理を Store の隔離下で実行し、Sendable な結果だけを返す。
    ///
    /// PersistentModel は自身が属する ModelContext への参照を持つため、actor の外へ
    /// 出して操作すると隔離が破れる。モデルに触る処理をこのクロージャに閉じ込め、
    /// 境界を越えるのは Domain 型だけにする。
    func perform<T: Sendable>(_ work: (ModelContext) throws -> T) throws -> T {
        try work(currentContext)
    }

    /// perform と同じだが、変更を確定させる。
    ///
    /// 失敗した変更は、捨てた Context からも書き込まれうるので rollback() で消す。
    /// それでも更新した値はメモリに残って読み出されるため、Context も作り直す。
    func performAndSave<T: Sendable>(_ work: (ModelContext) throws -> T) throws -> T {
        let context = currentContext
        do {
            let result = try work(context)
            guard context.hasChanges else { return result }
            try context.save()
            return result
        } catch {
            context.rollback()
            renewedContext = makeContext()
            throw error
        }
    }

    /// 自分で作った Context は自動保存がオンで始まる。@ModelActor が作るものに揃えて切る。
    private func makeContext() -> ModelContext {
        let context = ModelContext(modelContainer)
        context.autosaveEnabled = false
        return context
    }
}

extension ModelContext {
    func fetchOne<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) throws -> T? {
        var limited = descriptor
        limited.fetchLimit = 1
        return try fetch(limited).first
    }
}
