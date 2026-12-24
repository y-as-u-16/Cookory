import Foundation

/// 書き出しの結果。
struct ExportResult: Equatable, Sendable {
    /// 生成された ZIP。共有シートへ渡す。
    let archive: URL

    /// 読み出せず ZIP に入らなかった画像の枚数。
    let failedPhotoCount: Int
}

/// 全データを ZIP に書き出す。
///
/// クラウド同期が無い段階では、端末の紛失でデータが失われる。
/// 利用者が自分のデータを取り出せることを保証する（APP_DESIGN.md #18）。
struct ExportDataUseCase: Sendable {
    /// 一度に読む件数。数千件あっても端末が固まらないようページで回す。
    static let pageSize = 100

    /// 書き出し形式のバージョン。将来インポートを作るとき形式を判別するために使う。
    ///
    /// - 1: 食事・料理・調理履歴・食事の写真
    /// - 2: recipes.json とレシピのスクリーンショット、manifest の recipeCount を追加
    static let schemaVersion = 2

    private static let temporaryNamePrefix = "CookoryExport-"

    private let mealRepository: MealRecordRepository
    private let dishRepository: DishRepository
    private let imageStorage: ImageStorage
    private let fileManager: FileManager

    init(
        mealRepository: MealRecordRepository,
        dishRepository: DishRepository,
        imageStorage: ImageStorage,
        fileManager: FileManager = .default
    ) {
        self.mealRepository = mealRepository
        self.dishRepository = dishRepository
        self.imageStorage = imageStorage
        self.fileManager = fileManager
    }

    /// - Parameter progress: 0.0〜1.0。段階ごとに呼ばれる。
    func execute(
        progress: @Sendable (Double) -> Void = { _ in }
    ) async throws -> ExportResult {
        let payload = try await buildPayload(progress: progress)
        defer { try? fileManager.removeItem(at: payload.directory.deletingLastPathComponent()) }

        let archive = try ZipArchive.create(from: payload.directory, fileManager: fileManager)
        progress(1.0)

        let destination = fileManager.temporaryDirectory
            .appendingPathComponent("\(Self.temporaryNamePrefix)\(UUID().uuidString).zip")
        try? fileManager.removeItem(at: destination)
        try fileManager.moveItem(at: archive, to: destination)
        return ExportResult(archive: destination, failedPhotoCount: payload.failedPhotoCount)
    }

    /// 使い終わった ZIP を消す。残しても OS が一時フォルダを空けるまで容量を食うだけになる。
    func discard(_ archive: URL) {
        try? fileManager.removeItem(at: archive)
    }

    /// 前回までの起動で消しきれなかった ZIP と作業用ファイルを消す。
    ///
    /// - Parameter date: これより前に作られたものだけを消す。起動後に始めた書き出しは残す。
    static func removeLeftovers(
        createdBefore date: Date,
        in directory: URL = FileManager.default.temporaryDirectory
    ) {
        let fileManager = FileManager.default
        let files = (try? fileManager.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.creationDateKey]
        )) ?? []
        let prefixes = [temporaryNamePrefix, ZipArchive.temporaryNamePrefix]

        for file in files where prefixes.contains(where: file.lastPathComponent.hasPrefix) {
            guard let createdAt = try? file.resourceValues(forKeys: [.creationDateKey]).creationDate,
                  createdAt < date else { continue }
            try? fileManager.removeItem(at: file)
        }
    }

    /// ZIP にまとめる前のディレクトリを作る。中身の検証はここを見る。
    func buildPayload(
        progress: @Sendable (Double) -> Void = { _ in }
    ) async throws -> (directory: URL, failedPhotoCount: Int) {
        // 作業用ディレクトリで組み立て、成功したときだけ最終位置へ移す。
        // 途中で失敗しても壊れた ZIP を残さない。
        let workspace = fileManager.temporaryDirectory
            .appendingPathComponent("\(Self.temporaryNamePrefix)\(UUID().uuidString)", isDirectory: true)
        let payload = workspace.appendingPathComponent("CookoryExport", isDirectory: true)
        let imagesDirectory = payload.appendingPathComponent("images", isDirectory: true)

        var isComplete = false
        defer { if !isComplete { try? fileManager.removeItem(at: workspace) } }
        try fileManager.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)

        let meals = try await writeMeals(to: payload, imagesDirectory: imagesDirectory, progress: progress)
        progress(0.7)

        let dishes = try await writeDishes(to: payload)
        progress(0.8)

        let recipes = try await writeRecipes(
            of: dishes.dishIDs, to: payload, imagesDirectory: imagesDirectory
        )
        progress(0.9)

        let failedPhotoCount = meals.photos.failed + recipes.photos.failed

        try writeManifest(
            to: payload,
            mealCount: meals.recordCount,
            dishCount: dishes.dishIDs.count,
            dishLogCount: dishes.logCount,
            recipeCount: recipes.recordCount,
            photoCount: meals.photos.written + recipes.photos.written,
            failedPhotoCount: failedPhotoCount
        )

        progress(0.95)
        isComplete = true
        return (payload, failedPhotoCount)
    }

    private func writeMeals(
        to directory: URL,
        imagesDirectory: URL,
        progress: @Sendable (Double) -> Void
    ) async throws -> (recordCount: Int, photos: PhotoCounts) {
        var exported: [ExportedMeal] = []
        var photos = PhotoCounts()
        var offset = 0

        while true {
            let page = try await mealRepository.fetchPage(offset: offset, limit: Self.pageSize)
            guard !page.isEmpty else { break }

            for meal in page {
                exported.append(ExportedMeal(meal))
                photos = photos + (try await writePhotos(meal.photoIDs, to: imagesDirectory))
            }

            offset += page.count
            progress(min(0.7, Double(offset) / Double(offset + Self.pageSize) * 0.7))
        }

        try Self.encode(exported, to: directory.appendingPathComponent("meals.json"))
        return (exported.count, photos)
    }

    private func writeRecipes(
        of dishIDs: [UUID], to directory: URL, imagesDirectory: URL
    ) async throws -> (recordCount: Int, photos: PhotoCounts) {
        var exported: [ExportedRecipe] = []
        var photos = PhotoCounts()

        for dishID in dishIDs {
            guard let recipe = try await dishRepository.findRecipe(dishID: dishID) else { continue }
            exported.append(ExportedRecipe(recipe))
            photos = photos + (try await writePhotos(recipe.photoIDs, to: imagesDirectory))
        }

        try Self.encode(exported, to: directory.appendingPathComponent("recipes.json"))
        return (exported.count, photos)
    }

    /// 1 枚の失敗で書き出し全体を止めない。写真は後から回収できないが、
    /// 記録本体を救うほうが利用者の損失は小さい。失敗した枚数は画面と manifest で知らせる。
    private func writePhotos(_ ids: [UUID], to directory: URL) async throws -> PhotoCounts {
        var counts = PhotoCounts()
        for id in ids {
            guard let data = try? await imageStorage.load(id: id), !data.isEmpty else {
                counts.failed += 1
                continue
            }
            try data.write(to: directory.appendingPathComponent("\(id).jpg"))
            counts.written += 1
        }
        return counts
    }

    private struct PhotoCounts {
        var written = 0
        var failed = 0

        static func + (lhs: PhotoCounts, rhs: PhotoCounts) -> PhotoCounts {
            PhotoCounts(written: lhs.written + rhs.written, failed: lhs.failed + rhs.failed)
        }
    }

    private func writeDishes(to directory: URL) async throws -> (dishIDs: [UUID], logCount: Int) {
        let dishes = try await dishRepository.fetchAll()
        try Self.encode(dishes.map(ExportedDish.init), to: directory.appendingPathComponent("dishes.json"))

        var logs: [ExportedDishLog] = []
        for dish in dishes {
            logs.append(contentsOf: try await dishRepository.fetchLogs(dishID: dish.id).map(ExportedDishLog.init))
        }
        try Self.encode(logs, to: directory.appendingPathComponent("dish_logs.json"))

        return (dishes.map(\.id), logs.count)
    }

    private func writeManifest(
        to directory: URL, mealCount: Int, dishCount: Int, dishLogCount: Int,
        recipeCount: Int, photoCount: Int, failedPhotoCount: Int
    ) throws {
        try Self.encode(
            ExportManifest(
                schemaVersion: Self.schemaVersion,
                exportedAt: Date(),
                mealCount: mealCount,
                dishCount: dishCount,
                dishLogCount: dishLogCount,
                recipeCount: recipeCount,
                photoCount: photoCount,
                failedPhotoCount: failedPhotoCount
            ),
            to: directory.appendingPathComponent("manifest.json")
        )
    }

    private static func encode<T: Encodable>(_ value: T, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(value).write(to: url)
    }
}
