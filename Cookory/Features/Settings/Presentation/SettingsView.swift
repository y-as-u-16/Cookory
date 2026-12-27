import SwiftUI

struct SettingsView: View {
    @State private var viewModel: SettingsViewModel
    @Environment(AppSettings.self) private var appSettings
    @Environment(AdsGate.self) private var adsGate
    @State private var hasAdPrivacyError = false
    private let onImportPhotos: () -> Void

    init(viewModel: SettingsViewModel, onImportPhotos: @escaping () -> Void) {
        _viewModel = State(wrappedValue: viewModel)
        self.onImportPhotos = onImportPhotos
    }

    var body: some View {
        @Bindable var settings = appSettings
        List {
            Section(String(localized: L10n.settingsDataSection)) {
                Button(action: onImportPhotos) {
                    Label(L10n.importTitle, systemImage: "photo.stack")
                }
                exportRow
            }
            Section(String(localized: L10n.settingsAppearanceSection)) {
                Picker(String(localized: L10n.settingsTheme), selection: $settings.theme) {
                    ForEach(AppThemeMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                Picker(String(localized: L10n.settingsLanguage), selection: $settings.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.label).tag(language)
                    }
                }
            }
            Section(String(localized: L10n.settingsAboutSection)) {
                LabeledContent(String(localized: L10n.settingsVersion), value: viewModel.version)
                NavigationLink(String(localized: L10n.settingsLicense)) { LicenseView() }
                Link(String(localized: L10n.settingsPrivacy), destination: PrivacyPolicy.url())
                if adsGate.showsPrivacyOptions {
                    Button(String(localized: L10n.settingsAdPrivacy), action: showAdPrivacyOptions)
                }
            }
        }
        .navigationTitle(Text(L10n.settingsTitle))
        .task { await adsGate.refreshPrivacyOptions() }
        .alert(Text(L10n.settingsAdPrivacyError), isPresented: $hasAdPrivacyError) {}
        .sheet(
            isPresented: Binding(
                get: { viewModel.exportedFile != nil },
                set: { if !$0 { viewModel.dismissExport() } }
            )
        ) {
            if let url = viewModel.exportedFile {
                VStack(spacing: 16) {
                    if let message = viewModel.missingPhotosMessage {
                        InlineErrorView(message: message)
                    }
                    ShareLink(item: url) {
                        Label(L10n.settingsShareExport, systemImage: "square.and.arrow.up")
                    }
                }
                .padding()
                .presentationDetents([.medium])
            }
        }
    }

    private func showAdPrivacyOptions() {
        Task {
            do {
                try await adsGate.presentPrivacyOptions()
            } catch {
                hasAdPrivacyError = true
            }
        }
    }

    @ViewBuilder
    private var exportRow: some View {
        switch viewModel.exportState {
        case .exporting(let progress):
            ProgressView(value: progress) {
                Text(L10n.settingsExporting)
            }
        case .failed(let message):
            VStack(alignment: .leading, spacing: 8) {
                Text(message).appFont(.footnote).foregroundStyle(.secondary)
                Button(String(localized: L10n.captureRetry)) { Task { await viewModel.export() } }
            }
        case .idle, .ready:
            Button {
                Task { await viewModel.export() }
            } label: {
                Label(L10n.settingsExport, systemImage: "square.and.arrow.up")
            }
        }
    }
}

/// プライバシーポリシーの掲載先。App Store 申請に必須。
enum PrivacyPolicy {
    /// 日英以外の端末では preferredLocalizations と文言の言語が食い違うため、
    /// URL も文言と同じ翻訳ファイルから引く。
    static func url(from resource: LocalizedStringResource = L10n.settingsPrivacyURL) -> URL {
        URL(string: String(localized: resource))!
    }
}

private struct LicenseView: View {
    var body: some View {
        ScrollView {
            Text(L10n.settingsLicenseBody)
                .font(.footnote.monospaced())
                .padding()
        }
        .navigationTitle(Text(L10n.settingsLicense))
    }
}
