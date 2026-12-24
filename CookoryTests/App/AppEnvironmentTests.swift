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

    /// iPad でウィンドウを増やすと start がもう一度呼ばれる。そのとき別の
    /// ウィンドウで保存中の写真を消さない。
    @Test func 二度目のstartでは写真を片付けない() async throws {
        let container = try DependencyContainer.inMemory()
        let environment = AppEnvironment(launchedAt: Date().addingTimeInterval(60))
        await environment.start { container }
        let saving = try await container.imageStorage.save(makeJPEG())

        await environment.start { container }

        #expect(try await !container.imageStorage.load(id: saving.id).isEmpty)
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
