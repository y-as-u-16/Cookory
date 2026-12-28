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

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }()

    private func makePicker(hasCamera: Bool = true) -> CapturePicker {
        CapturePicker(calendar: calendar, isCameraAvailable: { hasCamera })
    }

    /// カレンダーが渡すのは、その日の 0 時。
    private func openCalendarDay(_ picker: CapturePicker, daysFromToday: Int) throws {
        let today = calendar.startOfDay(for: day)
        let chosen = try #require(calendar.date(byAdding: .day, value: daysFromToday, to: today))
        picker.open(on: chosen, now: day)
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

    /// 過去の料理は、もう撮ってある写真を選ぶことがほとんど（#150）。
    @Test func 過去の日なら写真選びを先に開く() throws {
        let picker = makePicker()

        try openCalendarDay(picker, daysFromToday: -1)

        #expect(!picker.isShowingCamera)
        #expect(picker.isShowingLibrary)
    }

    /// まだ来ていない日は、今日の記録として扱う。
    @Test(arguments: [0, 1])
    func 今日と未来の日はカメラを開く(daysFromToday: Int) throws {
        let picker = makePicker()

        try openCalendarDay(picker, daysFromToday: daysFromToday)

        #expect(picker.isShowingCamera)
        #expect(!picker.isShowingLibrary)
    }

    @Test func 過去の日の写真選びをやめると何も残らない() throws {
        let picker = makePicker()
        try openCalendarDay(picker, daysFromToday: -1)

        picker.isShowingLibrary = false

        #expect(!picker.isShowingCamera)
        #expect(picker.takeSelection() == nil)
    }

    @Test func 過去の日に選んだ写真をその日の記録として渡す() throws {
        let picker = makePicker()
        try openCalendarDay(picker, daysFromToday: -1)

        picker.selection = [item]
        let photos = try #require(picker.takeSelection())

        #expect(photos.source == .library([item]))
        #expect(photos.day == calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: day)))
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
        picker.open(on: day, now: day)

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
        picker.open(on: day, now: day)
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
        picker.open(on: day, now: day)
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
