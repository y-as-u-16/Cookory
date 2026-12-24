import Foundation
import Testing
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
}

@MainActor
struct SplashDurationTests {
    /// 最低表示時間は短く保つ。起動から記録までを速くするのが目的のアプリで、
    /// スプラッシュに時間を使うのは本末転倒。
    @Test func 最低表示時間は1秒以内() {
        #expect(RootView.minimumSplashDuration <= .seconds(1))
    }
}
