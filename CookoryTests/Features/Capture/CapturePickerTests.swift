import Foundation
import PhotosUI
import SwiftUI
import Testing
@testable import Cookory

/// 「記録する」で開くカメラと写真選びの切り替え（#136）。
@MainActor
struct CapturePickerTests {
    private let day = Date(timeIntervalSince1970: 1_700_000_000)
    private let image = Data("a".utf8)
    private let item = PhotosPickerItem(itemIdentifier: "A")

    private func makePicker(hasCamera: Bool = true) -> CapturePicker {
        CapturePicker(isCameraAvailable: { hasCamera })
    }

    @Test func カメラがあればカメラを開く() {
        let picker = makePicker()

        picker.open(on: nil)

        #expect(picker.isShowingCamera)
        #expect(!picker.isShowingLibrary)
    }

    @Test func カメラが無ければ写真選びを開く() {
        let picker = makePicker(hasCamera: false)

        picker.open(on: nil)

        #expect(!picker.isShowingCamera)
        #expect(picker.isShowingLibrary)
    }

    @Test func 撮らずに閉じると何も残らない() {
        let picker = makePicker()
        picker.open(on: nil)

        picker.isShowingCamera = false
        picker.cameraDidClose()

        #expect(!picker.isShowingLibrary)
        #expect(picker.takeSelection() == nil)
    }

    @Test func 写真選びはカメラが閉じきってから開く() {
        let picker = makePicker()
        picker.open(on: nil)

        picker.chooseFromLibrary()
        #expect(!picker.isShowingCamera)
        #expect(!picker.isShowingLibrary)

        picker.cameraDidClose()
        #expect(picker.isShowingLibrary)
    }

    /// 前に写真選びへ進んだことが残っていると、次にカメラを閉じたとき勝手に開く。
    @Test func 写真選びをやめたあとカメラを閉じても写真選びは開かない() {
        let picker = makePicker()
        picker.open(on: nil)
        picker.chooseFromLibrary()
        picker.cameraDidClose()
        picker.isShowingLibrary = false

        picker.open(on: nil)
        picker.isShowingCamera = false
        picker.cameraDidClose()

        #expect(!picker.isShowingLibrary)
    }

    @Test func 撮った写真を開いた日の記録として渡す() throws {
        let picker = makePicker()
        picker.open(on: day)

        let photos = try #require(picker.finishCamera(with: [image]))

        #expect(photos.source == .camera([image]))
        #expect(photos.day == day)
        #expect(!picker.isShowingCamera)
    }

    @Test func 一枚も撮っていなければ渡さずに閉じる() {
        let picker = makePicker()
        picker.open(on: nil)

        #expect(picker.finishCamera(with: []) == nil)
        #expect(!picker.isShowingCamera)
    }

    @Test func 続けて完了しても一度しか渡さない() {
        let picker = makePicker()
        picker.open(on: nil)

        #expect(picker.finishCamera(with: [image]) != nil)
        #expect(picker.finishCamera(with: [image]) == nil)
    }

    /// 閉じた通知が選択の通知より先に届いても、やめたとは扱わない。
    @Test func 閉じたあとに届いた選択も開いた日の記録として渡す() throws {
        let picker = makePicker()
        picker.open(on: day)
        picker.chooseFromLibrary()
        picker.cameraDidClose()

        picker.isShowingLibrary = false
        picker.selection = [item]
        let photos = try #require(picker.takeSelection())

        #expect(photos.source == .library([item]))
        #expect(photos.day == day)
    }

    /// 選択が残っていると、同じ写真を選び直しても変化が起きず反応しない。
    @Test func 渡した選択は残さない() {
        let picker = makePicker(hasCamera: false)
        picker.open(on: nil)
        picker.selection = [item]

        _ = picker.takeSelection()

        #expect(picker.selection.isEmpty)
        #expect(picker.takeSelection() == nil)
    }

    @Test func 日を選ばずに開き直すと前の日を引き継がない() throws {
        let picker = makePicker()
        picker.open(on: day)
        picker.isShowingCamera = false

        picker.open(on: nil)

        #expect(try #require(picker.finishCamera(with: [image])).day == nil)
    }

    /// 同じ写真を選び直しても別の記録として扱い、保存をやり直す。
    @Test func 同じ写真でも選び直すたびに別のものになる() {
        #expect(
            CapturedPhotos(source: .library([item]), day: nil)
                != CapturedPhotos(source: .library([item]), day: nil)
        )
    }
}
