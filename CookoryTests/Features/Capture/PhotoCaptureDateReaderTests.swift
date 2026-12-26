import Foundation
import Testing
@testable import Cookory

struct PhotoCaptureDateReaderTests {
    private let tokyo = TimeZone(identifier: "Asia/Tokyo")!

    private func date(_ iso: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: iso))
    }

    private func read(_ data: Data, now: String = "2026-09-20T12:00:00+09:00") throws -> Date? {
        PhotoCaptureDateReader.captureDate(in: data, now: try date(now), timeZone: tokyo)
    }

    @Test func 撮った日時を読む() throws {
        let photo = TestPhoto.jpeg(takenAt: "2026:09:19 18:30:15")

        #expect(try read(photo) == date("2026-09-19T18:30:15+09:00"))
    }

    @Test(arguments: [
        "0000:00:00 00:00:00", "2026:02:30 10:00:00", "2026:13:01 10:00:00",
        "2026:09:19 25:00:00", "2026-09-19", "", "こわれた値",
    ])
    func おかしな日付は撮影日なしとして扱う(text: String) throws {
        #expect(try read(TestPhoto.jpeg(takenAt: text)) == nil)
    }

    @Test func 撮影日の無い写真と写真でないデータはnil() throws {
        #expect(try read(TestPhoto.jpeg()) == nil)
        #expect(try read(Data("写真ではない".utf8)) == nil)
    }

    @Test func 未来の日付は撮影日なしとして扱う() throws {
        #expect(try read(TestPhoto.jpeg(takenAt: "2026:09:21 00:00:00")) == nil)
        #expect(try read(TestPhoto.jpeg(takenAt: "2026:09:20 12:00:00")) != nil)
    }

    @Test func 同じ日でまだ来ていない時刻なら今にする() throws {
        #expect(try read(TestPhoto.jpeg(takenAt: "2026:09:20 20:00:00")) == date("2026-09-20T12:00:00+09:00"))
    }

    /// 旅先で夜に撮った夕食が、帰国後に翌日の記録になるのを防ぐ。
    @Test func 時差のある場所の写真は撮った場所の日付になる() throws {
        let photo = TestPhoto.jpeg(takenAt: "2026:09:10 21:00:00", offset: "-10:00")

        #expect(try read(photo) == date("2026-09-10T21:00:00+09:00"))
    }

    @Test func 日付をまたぐ前後で別の日になる() throws {
        let before = try #require(try read(TestPhoto.jpeg(takenAt: "2026:09:18 23:59:59")))
        let after = try #require(try read(TestPhoto.jpeg(takenAt: "2026:09:19 00:00:00")))

        #expect(after.timeIntervalSince(before) == 1)
    }
}
