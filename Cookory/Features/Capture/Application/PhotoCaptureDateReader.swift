import Foundation
import ImageIO

/// 写真に残っている撮影日時を読む。位置情報には触れない。
nonisolated enum PhotoCaptureDateReader {
    /// - Returns: 撮影日時。記録が無い、値がおかしい、`now` の翌日以降のときは nil。
    ///
    /// 撮った場所の時計の日付をそのまま使う。時差を直すと、旅先の夕食が
    /// 帰国後に翌日の記録になる。
    static func captureDate(in data: Data, now: Date, timeZone: TimeZone = .current) -> Date? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let text = exif[kCGImagePropertyExifDateTimeOriginal] as? String,
              let date = date(from: text, timeZone: timeZone) else { return nil }
        return notAfter(now, date, timeZone: timeZone)
    }

    /// 時差のある所から着いた直後は、同じ日でも撮った時刻がまだ来ていないことがある。
    private static func notAfter(_ now: Date, _ date: Date, timeZone: TimeZone) -> Date? {
        guard date > now else { return date }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.isDate(date, inSameDayAs: now) ? now : nil
    }

    private static func date(from text: String, timeZone: TimeZone) -> Date? {
        let parts = text.split { $0 == ":" || $0 == " " }.map { Int($0) }
        guard parts.count == 6, let year = parts[0], let month = parts[1], let day = parts[2],
              let hour = parts[3], let minute = parts[4], let second = parts[5],
              (0..<24).contains(hour), (0..<60).contains(minute), (0..<60).contains(second)
        else { return nil }

        // EXIF は西暦で書かれる。端末が和暦の設定でも読み違えないようにする。
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let date = calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute, second: second
        )) else { return nil }
        // 2 月 30 日のような日付は、翌月に繰り上がって通ってしまう。
        let resolved = calendar.dateComponents([.year, .month, .day], from: date)
        guard resolved.year == year, resolved.month == month, resolved.day == day else { return nil }
        return date
    }
}
