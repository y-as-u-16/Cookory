import Foundation

/// どの記録やレシピからも使われていない写真を片付ける。
///
/// 画像は記録より先に保存するため、その間にアプリが終了すると画像だけが残る。
/// 画面からは見えず、消す手段も無い。
struct RemoveUnusedPhotosUseCase: Sendable {
    private let photoReferenceQuery: PhotoReferenceQuery
    private let imageStorage: ImageStorage

    init(photoReferenceQuery: PhotoReferenceQuery, imageStorage: ImageStorage) {
        self.photoReferenceQuery = photoReferenceQuery
        self.imageStorage = imageStorage
    }

    /// - Parameter launchedAt: アプリの起動時刻。これ以降の画像は保存の途中かもしれず、
    ///   まだ記録から参照されていなくても消さない。
    /// - Throws: 使われている写真を確かめられなければ、何も消さずに失敗する。
    func execute(launchedAt: Date) async throws {
        let storedIDs = try await imageStorage.storedIDs(createdBefore: launchedAt)
        guard !storedIDs.isEmpty else { return }

        let referencedIDs = try await photoReferenceQuery.referencedPhotoIDs()
        // 1 件も参照が無いのは、データベースのほうが失われた場合もあり得る。
        // 写真だけでも残っているなら、すべて消すより残すほうを選ぶ。
        guard !referencedIDs.isEmpty else { return }

        for id in storedIDs where !referencedIDs.contains(id) {
            // 1 件の失敗で残りを諦めない。消せなかった分は次の起動で試す。
            try? await imageStorage.delete(id: id)
        }
    }
}
