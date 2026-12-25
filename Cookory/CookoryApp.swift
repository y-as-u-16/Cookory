import SwiftUI
import UIKit

@main
struct CookoryApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var environment = AppEnvironment()
    @State private var settings = AppSettings()
    @State private var launchedAt = Date()

    var body: some Scene {
        WindowGroup {
            RootView()
                .appFont(.body)
                .environment(environment)
                .environment(settings)
                // テーマと言語を明示的に上書きする。端末設定に従う場合は nil。
                .preferredColorScheme(settings.theme.colorScheme)
                .environment(\.locale, settings.language.locale ?? Locale.current)
                .task {
                    ExportDataUseCase.removeLeftovers(createdBefore: launchedAt)
                    await environment.start()
                }
        }
    }
}

/// 文字サイズの設定を App の init で読むと、アクセントカラーが標準の青に戻る。
/// 起動が終わってから読む。
private final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        AppFont.applyToNavigationBar()
        return true
    }
}
