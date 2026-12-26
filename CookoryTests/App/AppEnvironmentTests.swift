import Foundation
import Testing
import UIKit
@testable import Cookory

@MainActor
struct AppEnvironmentTests {
    @Test func 初期状態はloading() {
        let environment = AppEnvironment()

        guard case .loading = environment.state else {
            Issue.record("初期状態が loading ではありません")
            return
        }
    }

    @Test func 組み立てに成功するとreadyになる() {
        let environment = AppEnvironment()

        environment.bootstrap { try DependencyContainer.inMemory() }

        guard case .ready = environment.state else {
            Issue.record("ready になっていません")
            return
        }
    }

    /// 初期化の失敗でクラッシュさせない。利用者にはただの強制終了に見えるため。
    @Test func 組み立てに失敗してもクラッシュしない() {
        let environment = AppEnvironment()

        environment.bootstrap { throw DomainError.persistenceFailed }

        guard case .failed = environment.state else {
            Issue.record("failed になっていません")
            return
        }
    }

    @Test func デモデータの投入に失敗したら空の画面を出さずfailedになる() async {
        let environment = AppEnvironment()

        await environment.start(
            using: { try DependencyContainer.inMemory() },
            seedingWith: { _ in throw DomainError.imageStorageFailed }
        )

        guard case .failed = environment.state else {
            Issue.record("failed になっていません")
            return
        }
    }

    @Test func 起動引数が無ければデモデータを入れずにreadyになる() async throws {
        let environment = AppEnvironment()

        await environment.start(using: { try DependencyContainer.inMemory() })

        guard case .ready(let container) = environment.state else {
            Issue.record("ready になっていません")
            return
        }
        #expect(try await container.mealRepository.fetchRecent(limit: 1).isEmpty)
    }

    @Test func 起動すると前回残った写真が片付く() async throws {
        let container = try DependencyContainer.inMemory()
        let unused = try await container.imageStorage.save(makeJPEG())
        let used = try await container.createMealRecord.execute(
            images: [makeJPEG()], occurredAt: Date()
        )
        let environment = AppEnvironment(launchedAt: Date().addingTimeInterval(1))

        await environment.start { container }

        await #expect(throws: DomainError.notFound(id: unused.id)) {
            try await container.imageStorage.load(id: unused.id)
        }
        let photoID = try #require(used.photoIDs.first)
        #expect(try await !container.imageStorage.load(id: photoID).isEmpty)
    }

    /// 画面が作り直されると start がもう一度呼ばれる。保存中の写真を消さない。
    @Test func 二度目のstartでは写真を片付けない() async throws {
        let container = try DependencyContainer.inMemory()
        try await container.createMealRecord.execute(images: [makeJPEG()], occurredAt: Date())
        let environment = AppEnvironment(launchedAt: Date().addingTimeInterval(60))
        await environment.start { container }
        let saving = try await container.imageStorage.save(makeJPEG())

        await environment.start { container }

        #expect(try await !container.imageStorage.load(id: saving.id).isEmpty)
    }

    /// 起動後に保存された写真は、記録に載る途中かもしれない。
    @Test func 起動時刻より後に保存された写真は片付けない() async throws {
        let container = try DependencyContainer.inMemory()
        let environment = AppEnvironment(launchedAt: Date().addingTimeInterval(-60))
        try await container.createMealRecord.execute(images: [makeJPEG()], occurredAt: Date())
        let saving = try await container.imageStorage.save(makeJPEG())

        await environment.start { container }

        #expect(try await !container.imageStorage.load(id: saving.id).isEmpty)
    }

    /// 片付けは後回しにできる。失敗を理由にアプリを使えなくしない。
    @Test func 写真の片付けに失敗しても起動する() async throws {
        let base = try DependencyContainer.inMemory()
        _ = try await base.imageStorage.save(makeJPEG())
        let container = DependencyContainer(
            mealRepository: base.mealRepository, dishRepository: base.dishRepository,
            imageStorage: base.imageStorage, calendarMealQuery: base.calendarMealQuery,
            cookbookQuery: base.cookbookQuery, searchQuery: base.searchQuery,
            photoReferenceQuery: FailingPhotoReferenceQuery()
        )
        let environment = AppEnvironment(launchedAt: Date().addingTimeInterval(1))

        await environment.start { container }

        guard case .ready = environment.state else {
            Issue.record("ready になっていません")
            return
        }
    }

    private struct FailingPhotoReferenceQuery: PhotoReferenceQuery {
        func referencedPhotoIDs() async throws -> Set<UUID> { throw DomainError.persistenceFailed }
        func recordedLibraryPhotoIDs() async throws -> Set<String> { throw DomainError.persistenceFailed }
    }

    private func makeJPEG() -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).jpegData(withCompressionQuality: 1) {
            UIColor.orange.setFill()
            $0.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
    }
}

@MainActor
struct SplashDurationTests {
    /// 最低表示時間は短く保つ。起動から記録までを速くするのが目的のアプリで、
    /// スプラッシュに時間を使うのは本末転倒。
    @Test func 最低表示時間は1秒以内() {
        #expect(RootView.minimumSplashDuration <= .seconds(1))
    }
}
