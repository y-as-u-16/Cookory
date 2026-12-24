import Foundation
import Testing
@testable import Cookory

@MainActor
struct SettingsViewModelTests {
    private func make(
        meals: InMemoryMealRecordRepository = InMemoryMealRecordRepository(),
        storage: InMemoryImageStorage = InMemoryImageStorage(),
        cleanupDelay: Duration = SettingsViewModel.defaultCleanupDelay
    ) -> SettingsViewModel {
        SettingsViewModel(
            exportData: ExportDataUseCase(
                mealRepository: meals,
                dishRepository: InMemoryDishRepository(),
                imageStorage: storage
            ),
            cleanupDelay: cleanupDelay
        )
    }

    @Test func 初期状態はidle() {
        #expect(make().exportState == .idle)
    }

    @Test func 書き出すとファイルができる() async throws {
        let viewModel = make()

        await viewModel.export()

        let url = try #require(viewModel.exportedFile)
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test func 記録が無くても書き出せる() async {
        let viewModel = make()

        await viewModel.export()

        #expect(viewModel.exportedFile != nil)
    }

    @Test func 読めない写真があると枚数を知らせる() async throws {
        let meals = InMemoryMealRecordRepository()
        try await meals.save(
            MealRecord(occurredAt: Date()).addingPhoto(UUID()).addingPhoto(UUID())
        )
        let viewModel = make(meals: meals)

        await viewModel.export()

        #expect(viewModel.exportedFile != nil)
        let message = try #require(viewModel.missingPhotosMessage)
        #expect(String(localized: message).contains("2"))
    }

    @Test func 写真が揃っていれば何も知らせない() async throws {
        let meals = InMemoryMealRecordRepository()
        let storage = InMemoryImageStorage()
        let photo = try await storage.save(Data("photo".utf8))
        try await meals.save(MealRecord(occurredAt: Date()).addingPhoto(photo.id))
        let viewModel = make(meals: meals, storage: storage)

        await viewModel.export()

        #expect(viewModel.exportedFile != nil)
        #expect(viewModel.missingPhotosMessage == nil)
    }

    @Test func 書き出し後に閉じるとidleに戻る() async {
        let viewModel = make()
        await viewModel.export()

        viewModel.dismissExport()

        #expect(viewModel.exportState == .idle)
        #expect(viewModel.exportedFile == nil)
    }

    @Test func 閉じた書き出しのZIPは後で消える() async throws {
        let viewModel = make(cleanupDelay: .zero)
        await viewModel.export()
        let url = try #require(viewModel.exportedFile)

        viewModel.dismissExport()
        await viewModel.cleanup?.value

        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    /// 共有シートを閉じたあとも、送信が続いていることがある。
    @Test func 閉じた直後はまだZIPを消さない() async throws {
        let viewModel = make()
        await viewModel.export()
        let url = try #require(viewModel.exportedFile)
        defer { try? FileManager.default.removeItem(at: url) }

        viewModel.dismissExport()
        await Task.yield()

        #expect(FileManager.default.fileExists(atPath: url.path))
        viewModel.cleanup?.cancel()
    }

    /// 前の ZIP の後始末が、次に書き出した ZIP まで消してはならない。
    @Test func 続けて書き出しても開いているZIPは消えない() async throws {
        let viewModel = make(cleanupDelay: .zero)
        await viewModel.export()
        viewModel.dismissExport()
        let cleanup = viewModel.cleanup
        await viewModel.export()
        await cleanup?.value

        let url = try #require(viewModel.exportedFile)
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    /// バージョンはビルド設定から取る。直書きすると更新のたびに直し忘れる。
    @Test func バージョンがビルド設定から取れる() {
        let viewModel = make()

        #expect(!viewModel.version.isEmpty)
        #expect(viewModel.version.contains("("))
    }

    @Test func 書き出しに失敗するとメッセージが入る() async {
        let meals = InMemoryMealRecordRepository()
        await meals.setError(.persistenceFailed)
        let viewModel = make(meals: meals)

        await viewModel.export()

        guard case .failed(let message) = viewModel.exportState else {
            Issue.record("failed になっていません")
            return
        }
        #expect(!String(localized: message).contains("DomainError"))
    }
}

@MainActor
struct AppTabTests {
    /// Memory は Phase 1.1。MVP のタブには含めない。
    @Test func MVPのタブは4つ() {
        #expect(AppTab.allCases.count == 4)
        #expect(!AppTab.allCases.map(\.rawValue).contains("memory"))
    }

    /// タブごとに独立した Router を持たないと、あるタブで開いた詳細が
    /// 別のタブにも現れる。
    @Test func タブごとに独立したRouterを持つ() {
        let routers = AppRouter.perTab()

        #expect(routers.count == AppTab.allCases.count)

        routers[.home]?.push(.settings)

        #expect(routers[.home]?.path.count == 1)
        #expect(routers[.calendar]?.path.isEmpty == true)
    }

    @Test func すべてのタブに表示名とアイコンがある() {
        for tab in AppTab.allCases {
            #expect(!String(localized: tab.title).isEmpty)
            #expect(!tab.systemImage.isEmpty)
        }
    }
}
