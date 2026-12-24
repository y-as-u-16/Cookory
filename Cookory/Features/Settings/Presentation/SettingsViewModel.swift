import Foundation
import Observation

@MainActor
@Observable
final class SettingsViewModel {
    enum ExportState: Equatable {
        case idle
        case exporting(Double)
        case ready(ExportResult)
        case failed(LocalizedStringResource)
    }

    private(set) var exportState: ExportState = .idle

    /// 閉じた書き出しの後始末。
    private(set) var cleanup: Task<Void, Never>?

    /// 共有シートを閉じたあとも、AirDrop などの送信が続くことがある。
    /// 完了を知る手段が無いため、すぐには消さずに待つ。
    static let defaultCleanupDelay: Duration = .seconds(600)

    private let exportData: ExportDataUseCase
    private let bundle: Bundle
    private let cleanupDelay: Duration

    init(
        exportData: ExportDataUseCase,
        bundle: Bundle = .main,
        cleanupDelay: Duration = SettingsViewModel.defaultCleanupDelay
    ) {
        self.cleanupDelay = cleanupDelay
        self.exportData = exportData
        self.bundle = bundle
    }

    /// ビルド設定から取る。ここに直書きすると更新のたびに直し忘れる。
    var version: String {
        let short = bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-"
        let build = bundle.infoDictionary?["CFBundleVersion"] as? String ?? "-"
        return "\(short) (\(build))"
    }

    var isExporting: Bool {
        if case .exporting = exportState { return true }
        return false
    }

    var exportedFile: URL? {
        guard case .ready(let result) = exportState else { return nil }
        return result.archive
    }

    /// 欠けがあるときだけ値を返す。写真が抜けたバックアップを
    /// 完全なものだと思わせないため、共有する前に見せる。
    var missingPhotosMessage: LocalizedStringResource? {
        guard case .ready(let result) = exportState, result.failedPhotoCount > 0 else { return nil }
        return L10n.settingsExportMissingPhotos(result.failedPhotoCount)
    }

    func export() async {
        // 二重実行を防ぐ。書き出しは重く、並行して走らせる意味がない。
        guard !isExporting else { return }

        exportState = .exporting(0)
        do {
            let result = try await exportData.execute { [weak self] progress in
                Task { @MainActor in
                    guard let self, self.isExporting else { return }
                    self.exportState = .exporting(progress)
                }
            }
            exportState = .ready(result)
        } catch {
            exportState = .failed(L10n.errorExport)
        }
    }

    func dismissExport() {
        let archive = exportedFile
        exportState = .idle
        guard let archive else { return }

        // self を持たせない。設定画面を離れても後始末は最後まで行う。
        cleanup = Task { [exportData, cleanupDelay] in
            try? await Task.sleep(for: cleanupDelay)
            exportData.discard(archive)
        }
    }
}
