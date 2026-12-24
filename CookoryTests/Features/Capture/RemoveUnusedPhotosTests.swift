import Foundation
import SwiftData
import Testing
@testable import Cookory

/// 使用中の写真を消すと取り返しがつかない。消す条件と、消さない条件の両方を守る。
@MainActor
struct RemoveUnusedPhotosTests {
    private let store: SwiftDataStore
    private let storage = InMemoryImageStorage()

    init() throws {
        store = try SwiftDataStore.makeInMemory()
    }

    private var useCase: RemoveUnusedPhotosUseCase {
        RemoveUnusedPhotosUseCase(
            photoReferenceQuery: SwiftDataPhotoReferenceQuery(store: store), imageStorage: storage
        )
    }

    private func savePhoto() async throws -> UUID {
        try await storage.save(Data("a".utf8)).id
    }

    /// これまでに保存した写真が、すべて前回までの起動で保存されたものになる時刻。
    private var nextLaunch: Date { Date().addingTimeInterval(1) }

    @Test func どこからも使われていない写真を消す() async throws {
        let unused = try await savePhoto()

        try await useCase.execute(launchedAt: nextLaunch)

        #expect(!storage.contains(id: unused))
    }

    @Test func 食事の記録で使っている写真は消さない() async throws {
        let photoIDs = [try await savePhoto(), try await savePhoto()]
        let unused = try await savePhoto()
        try await SwiftDataMealRecordRepository(store: store)
            .save(MealRecord(occurredAt: Date(), photoIDs: photoIDs))

        try await useCase.execute(launchedAt: nextLaunch)

        #expect(photoIDs.allSatisfy { storage.contains(id: $0) })
        #expect(!storage.contains(id: unused))
    }

    @Test func レシピに貼った画像は消さない() async throws {
        let photoIDs = [try await savePhoto(), try await savePhoto()]
        let unused = try await savePhoto()
        try await SwiftDataDishRepository(store: store)
            .save(Recipe(dishID: UUID()).addingPhotos(photoIDs, at: Date()))

        try await useCase.execute(launchedAt: nextLaunch)

        #expect(photoIDs.allSatisfy { storage.contains(id: $0) })
        #expect(!storage.contains(id: unused))
    }

    /// 起動後に保存された画像は、これから記録に載る途中かもしれない。
    @Test func 起動後に保存された写真は使われていなくても消さない() async throws {
        let launchedAt = Date()
        let saving = try await savePhoto()

        try await useCase.execute(launchedAt: launchedAt)

        #expect(storage.contains(id: saving))
    }

    /// 参照を見落としたまま続けると、使っている写真まで消える。
    @Test(arguments: ["壊れた値", #"["not-a-uuid"]"#])
    func レシピの参照が読めなければ何も消さない(brokenJSON: String) async throws {
        let photoID = try await savePhoto()
        try await store.performAndSave { context in
            context.insert(RecipeModel(
                id: UUID(), dishID: UUID(), ingredients: nil, steps: nil, linksJSON: nil,
                photoIDsJSON: brokenJSON, createdAt: Date(), updatedAt: Date()
            ))
        }

        await #expect(throws: DomainError.persistenceFailed) {
            try await useCase.execute(launchedAt: nextLaunch)
        }

        #expect(storage.contains(id: photoID))
    }
}
