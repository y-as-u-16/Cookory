import Foundation
import Testing
@testable import Cookory

@MainActor
struct DemoDataSeederTests {
    private static let photoCount = 13

    private func makeEmptyDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("DemoDataSeederTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func texts(in container: DependencyContainer) async throws -> [String] {
        let dishes = try await container.dishRepository.fetchAll()
        let meals = try await container.mealRepository.fetchRecent(limit: 100)
        var logs: [DishLog] = []
        for dish in dishes {
            logs += try await container.dishRepository.fetchLogs(dishID: dish.id)
        }
        return dishes.map(\.name.value) + meals.compactMap(\.note) + logs.compactMap(\.note)
    }

    private func containsJapanese(_ text: String) -> Bool {
        text.range(of: #"[\p{Hiragana}\p{Katakana}\p{Han}]"#, options: .regularExpression) != nil
    }

    @Test(arguments: DemoLanguage.allCases)
    func 写真入りの記録が投入される(language: DemoLanguage) async throws {
        let container = try DependencyContainer.inMemory()

        try await DemoDataSeeder(container: container, language: language).seed()

        let meals = try await container.mealRepository.fetchRecent(limit: 100)
        let dishes = try await container.dishRepository.fetchAll()
        #expect(meals.count == 10)
        #expect(meals.flatMap(\.photoIDs).count == Self.photoCount)
        #expect(dishes.count == 8)
        #expect(dishes.filter(\.isFavorite).map(\.name.value) == [DemoEntry.favoriteDish.text(in: language)])
        #expect(meals.first?.photoIDs.count == 3)
    }

    @Test(arguments: DemoLanguage.allCases)
    func 食事と料理のメモが言語どおりに保存される(language: DemoLanguage) async throws {
        let container = try DependencyContainer.inMemory()

        try await DemoDataSeeder(container: container, language: language).seed()

        let saved = try await texts(in: container)
        let expected = DemoEntry.all.compactMap(\.mealNote) + DemoEntry.all.map(\.logNote)
        #expect(expected.count == 14)
        #expect(Set(expected.map { $0.text(in: language) }).isSubset(of: saved))
    }

    @Test func 英語版に日本語が残らない() async throws {
        let container = try DependencyContainer.inMemory()

        try await DemoDataSeeder(container: container, language: .english).seed()

        let remaining = try await texts(in: container).filter(containsJapanese)
        #expect(remaining.isEmpty)
    }

    @Test func 日本語版の料理名は日本語になる() async throws {
        let container = try DependencyContainer.inMemory()

        try await DemoDataSeeder(container: container, language: .japanese).seed()

        let names = try await container.dishRepository.fetchAll().map(\.name.value)
        #expect(names.allSatisfy(containsJapanese))
    }

    /// 途中まで入ると、写真を直しても「記録あり」と見なされて二度と投入されない。
    @Test func 写真が無ければ何も入れずに失敗しやり直せる() async throws {
        let container = try DependencyContainer.inMemory()
        let emptyDirectory = try makeEmptyDirectory()
        defer { try? FileManager.default.removeItem(at: emptyDirectory) }

        await #expect(throws: DemoDataError.self) {
            try await DemoDataSeeder(
                container: container, language: .japanese, photosDirectory: emptyDirectory
            ).seed()
        }
        #expect(try await container.mealRepository.fetchRecent(limit: 1).isEmpty)
        #expect(try await container.dishRepository.fetchAll().isEmpty)

        try await DemoDataSeeder(container: container, language: .japanese).seed()
        #expect(try await container.mealRepository.fetchRecent(limit: 100).count == 10)
    }

    @Test func 一部の写真だけ欠けていても何も入れない() async throws {
        let container = try DependencyContainer.inMemory()
        let directory = try makeEmptyDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let names = Set(DemoEntry.all.flatMap(\.photoNames)).subtracting(["buri-daikon"])
        for name in names {
            try FileManager.default.copyItem(
                at: DemoDataSeeder.defaultPhotosDirectory.appendingPathComponent("\(name).jpg"),
                to: directory.appendingPathComponent("\(name).jpg")
            )
        }

        await #expect(throws: DemoDataError.photoUnreadable(name: "buri-daikon")) {
            try await DemoDataSeeder(
                container: container, language: .japanese, photosDirectory: directory
            ).seed()
        }
        #expect(try await container.mealRepository.fetchRecent(limit: 1).isEmpty)
    }

    @Test func 既に記録があれば投入しない() async throws {
        let container = try DependencyContainer.inMemory()
        try await container.mealRepository.save(
            MealRecord(occurredAt: Date(), photoIDs: [], createdAt: Date())
        )

        try await DemoDataSeeder(container: container, language: .japanese).seed()

        #expect(try await container.mealRepository.fetchRecent(limit: 100).count == 1)
        #expect(try await container.dishRepository.fetchAll().isEmpty)
    }

    @Test func 置いてある写真とデモデータが過不足なく対応する() throws {
        let files = try FileManager.default
            .contentsOfDirectory(at: DemoDataSeeder.defaultPhotosDirectory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "jpg" }
            .map { $0.deletingPathExtension().lastPathComponent }
        let used = DemoEntry.all.flatMap(\.photoNames)

        #expect(used.count == Self.photoCount)
        #expect(Set(files) == Set(used))
    }

    @Test(arguments: [
        ("ja_JP", ["en"], DemoLanguage.japanese),
        ("en_US", ["ja"], DemoLanguage.english),
    ])
    func アプリ内の言語設定を端末の言語より優先する(
        override: String, preferred: [String], expected: DemoLanguage
    ) {
        #expect(DemoLanguage(override: Locale(identifier: override), preferred: preferred) == expected)
    }

    @Test func 言語設定が無ければ端末の言語に従う() {
        #expect(DemoLanguage(override: nil, preferred: ["ja"]) == .japanese)
        #expect(DemoLanguage(override: nil, preferred: ["en"]) == .english)
    }
}
