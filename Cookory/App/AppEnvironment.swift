import SwiftUI

/// DependencyContainer を SwiftUI の Environment に載せるための橋渡し。
///
/// EnvironmentKey に defaultValue を置かない。組み立てに失敗し得る依存に
/// 既定値を与えると、配線を忘れた View が黙って別のストレージを使い始める。
private struct DependencyContainerKey: EnvironmentKey {
    static let defaultValue: DependencyContainer? = nil
}

extension EnvironmentValues {
    var dependencies: DependencyContainer? {
        get { self[DependencyContainerKey.self] }
        set { self[DependencyContainerKey.self] = newValue }
    }
}

extension View {
    func dependencies(_ container: DependencyContainer) -> some View {
        environment(\.dependencies, container)
    }
}

/// アプリ起動時の状態。
///
/// 永続化の初期化は失敗し得る。fatalError で落とすと利用者には
/// ただのクラッシュにしか見えないため、失敗を状態として持つ。
@MainActor
@Observable
final class AppEnvironment {
    enum State {
        case loading
        case ready(DependencyContainer)
        case failed
    }

    private(set) var state: State = .loading
    let routers = AppRouter.perTab()

    private let launchedAt: Date
    private var hasRemovedUnusedPhotos = false

    init(launchedAt: Date = Date()) {
        self.launchedAt = launchedAt
    }

    func bootstrap(using build: () throws -> DependencyContainer = { try DependencyContainer.live() }) {
        do {
            state = .ready(try build())
        } catch {
            state = .failed
        }
    }

    /// 組み立て後、必要ならデモデータを入れてから ready にする。
    ///
    /// 先に ready にすると Home が投入前に読み込みを始め、空の画面が撮れる。
    func start(using build: () throws -> DependencyContainer = { try DependencyContainer.live() }) async {
        do {
            let container = try build()
            await removeUnusedPhotosOnce(in: container)
            if DemoDataSeeder.isRequested {
                try? await DemoDataSeeder(container: container).seed()
            }
            state = .ready(container)
        } catch {
            state = .failed
        }
    }

    /// 使用中の写真を守るのは launchedAt の条件。端末の時計が戻されても保存中の写真と
    /// 重ならないよう、記録を始められる前に 1 度だけ行う（start は再び呼ばれ得る）。
    private func removeUnusedPhotosOnce(in container: DependencyContainer) async {
        guard !hasRemovedUnusedPhotos else { return }
        hasRemovedUnusedPhotos = true
        // 失敗しても困るのは容量だけで、次の起動でまた試す。起動は止めない。
        try? await container.removeUnusedPhotos.execute(launchedAt: launchedAt)
    }
}
