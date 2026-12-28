import Foundation
import Observation
import PhotosUI
import SwiftUI

/// 記録する写真を用意する、カメラと写真選びの出し入れ。
///
/// 開いた画面の上に直接重ね、写真が決まるまで画面を進めない。
/// やめたときは閉じるだけで元の画面に戻る（#136）。
@MainActor
@Observable
final class CapturePicker {
    /// 1 回の食卓で扱える枚数の上限。撮影と選択で揃える。
    /// 画像の保存が直列なため、多すぎると待ち時間が体感できるほど伸びる。
    static let photoLimit = 10

    var isShowingCamera = false
    var isShowingLibrary = false
    var selection: [PhotosPickerItem] = []

    @ObservationIgnored private var day: Date?
    @ObservationIgnored private var opensLibraryAfterCamera = false
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let isCameraAvailable: @MainActor () -> Bool

    init(
        calendar: Calendar = .current,
        isCameraAvailable: @escaping @MainActor () -> Bool = { CameraSession.isAvailable }
    ) {
        self.calendar = calendar
        self.isCameraAvailable = isCameraAvailable
    }

    /// - Parameter day: 記録する日。nil なら今日の記録にする。
    func open(on day: Date?, now: Date = Date()) {
        self.day = day
        // 過去の料理は、もう撮ってある写真を選ぶことがほとんど。
        let isPastDay = day.map { $0 < calendar.startOfDay(for: now) } ?? false
        if isCameraAvailable(), !isPastDay {
            isShowingCamera = true
        } else {
            isShowingLibrary = true
        }
    }

    /// カメラが閉じきる前に開くと、写真選びが出ないことがある。
    func chooseFromLibrary() {
        opensLibraryAfterCamera = true
        isShowingCamera = false
    }

    func cameraDidClose() {
        guard opensLibraryAfterCamera else { return }
        opensLibraryAfterCamera = false
        isShowingLibrary = true
    }

    /// 閉じる動きの途中でもボタンは押せる。2 回目を通すと同じ写真の記録が 2 件できる。
    func finishCamera(with images: [Data]) -> CapturedPhotos? {
        guard isShowingCamera else { return nil }
        isShowingCamera = false
        guard !images.isEmpty else { return nil }
        return CapturedPhotos(source: .camera(images), day: day)
    }

    /// 選択を残すと、同じ写真を選び直したときに変化が起きず反応しない。
    func takeSelection() -> CapturedPhotos? {
        guard !selection.isEmpty else { return nil }
        defer { selection = [] }
        return CapturedPhotos(source: .library(selection), day: day)
    }
}

extension View {
    /// カメラか写真選びを、この画面の上に重ねられるようにする。
    func capturePicker(
        _ picker: CapturePicker, onPick: @escaping (CapturedPhotos) -> Void
    ) -> some View {
        modifier(CapturePickerModifier(picker: picker, onPick: onPick))
    }
}

private struct CapturePickerModifier: ViewModifier {
    @Bindable var picker: CapturePicker
    let onPick: (CapturedPhotos) -> Void

    func body(content: Content) -> some View {
        content
            .photosPicker(
                isPresented: $picker.isShowingLibrary,
                selection: $picker.selection,
                maxSelectionCount: CapturePicker.photoLimit,
                matching: .images,
                photoLibrary: .shared()
            )
            .onChange(of: picker.selection) {
                if let photos = picker.takeSelection() { onPick(photos) }
            }
            .fullScreenCover(
                isPresented: $picker.isShowingCamera, onDismiss: picker.cameraDidClose
            ) {
                MultiPhotoCameraView(
                    limit: CapturePicker.photoLimit,
                    onFinish: { images in
                        guard let photos = picker.finishCamera(with: images) else { return }
                        // 同じ更新で進めると、動きを切った遷移に巻き込まれてカメラが急に消える。
                        Task { onPick(photos) }
                    },
                    onChooseFromLibrary: picker.chooseFromLibrary,
                    onCancel: { picker.isShowingCamera = false }
                )
                .ignoresSafeArea()
            }
    }
}
