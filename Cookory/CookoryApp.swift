import SwiftUI

@main
struct CookoryApp: App {
    @State private var environment = AppEnvironment()
    @State private var settings = AppSettings()
    @State private var launchedAt = Date()

    init() {
        AppFont.applyToNavigationBar()
    }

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
