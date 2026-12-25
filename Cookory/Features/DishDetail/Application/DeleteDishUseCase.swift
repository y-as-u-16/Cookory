import Foundation

/// 記録が 0 件の料理を、レシピと貼った画像ごと削除する。
struct DeleteDishUseCase: Sendable {
    private let dishRepository: DishRepository
    private let imageStorage: ImageStorage

    init(dishRepository: DishRepository, imageStorage: ImageStorage) {
        self.dishRepository = dishRepository
        self.imageStorage = imageStorage
    }

    func execute(id: UUID) async throws {
        // 記録のある料理を消すと、その日の記録から料理が抜け落ちる。
        guard try await dishRepository.fetchLogs(dishID: id).isEmpty else {
            throw DomainError.invalidInput(reason: "記録のある料理は削除できません")
        }

        let photoIDs = try await dishRepository.findRecipe(dishID: id)?.photoIDs ?? []
        try await dishRepository.delete(id: id)

        // 失敗しても残るのは参照されないファイルだけで、後から回収できる。
        for photoID in photoIDs {
            try? await imageStorage.delete(id: photoID)
        }
    }
}
