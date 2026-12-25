#if DEBUG
import Foundation

enum DemoDataError: Error, Equatable {
    case photoUnreadable(name: String)
}

/// App Store 掲載用スクリーンショットのためのデモデータ。
///
/// `-seedDemoData` を付けて起動したときだけ動く。実データを汚さないよう、
/// 既に記録があれば何もしない。
///
/// 写真はアプリに同梱せず、リポジトリ内のファイルを直接読む。配布用アプリの
/// 容量を増やさないためで、読めるのは Mac 上のシミュレータに限られる。
struct DemoDataSeeder: Sendable {
    static let launchArgument = "-seedDemoData"

    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains(launchArgument)
    }

    /// `#filePath` はビルドした Mac の絶対パスになる。公開するバイナリに
    /// 残さないため、このファイルを `#if DEBUG` の外へ出さないこと。
    static var defaultPhotosDirectory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Demo
            .deletingLastPathComponent() // App
            .deletingLastPathComponent() // Cookory
            .deletingLastPathComponent()
            .appendingPathComponent("tools/appstore/demo-photos", isDirectory: true)
    }

    private let container: DependencyContainer
    private let language: DemoLanguage
    private let photosDirectory: URL

    init(
        container: DependencyContainer,
        language: DemoLanguage = .current,
        photosDirectory: URL = DemoDataSeeder.defaultPhotosDirectory
    ) {
        self.container = container
        self.language = language
        self.photosDirectory = photosDirectory
    }

    func seed(now: Date = Date(), calendar: Calendar = .current) async throws {
        guard try await container.mealRepository.fetchRecent(limit: 1).isEmpty else { return }

        // 途中で失敗すると半端な記録が残り、次回は「記録あり」で投入されなくなる。
        // 書き込む前にすべての写真を読み切る。
        let loaded = try DemoEntry.all.map { (entry: $0, images: try loadPhotos($0.photoNames)) }

        for (entry, images) in loaded.reversed() {
            try await save(entry, images: images, now: now, calendar: calendar)
        }

        // 図鑑と Dish Detail に「お気に入り」が出るようにする。
        if let favorite = DishName(DemoEntry.favoriteDish.text(in: language)),
           let dish = try await container.dishRepository.find(name: favorite) {
            try await container.dishRepository.save(dish.favoriteToggled())
        }
    }

    private func save(
        _ entry: DemoEntry, images: [Data], now: Date, calendar: Calendar
    ) async throws {
        guard let dishName = DishName(entry.dish.text(in: language)) else { return }
        let occurredAt = calendar.date(byAdding: .day, value: -entry.daysAgo, to: now) ?? now

        let meal = try await container.createMealRecord.execute(
            images: images, occurredAt: occurredAt, now: occurredAt
        )
        try await container.updateMealRecord.updateMeal(
            id: meal.id,
            mealType: entry.mealType,
            note: entry.mealNote?.text(in: language),
            now: occurredAt
        )
        try await container.assignDishToMeal.execute(
            mealRecordID: meal.id,
            dishName: dishName,
            rating: DishRating(entry.rating),
            note: entry.logNote.text(in: language),
            now: occurredAt
        )
    }

    private func loadPhotos(_ names: [String]) throws -> [Data] {
        try names.map { name in
            let url = photosDirectory.appendingPathComponent("\(name).jpg")
            guard let data = try? Data(contentsOf: url), !data.isEmpty else {
                throw DemoDataError.photoUnreadable(name: name)
            }
            return data
        }
    }
}
#endif
