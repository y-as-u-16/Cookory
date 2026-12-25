import SwiftUI

/// アプリの色。画面ごとに値を書かず、ここから使う。
///
/// ボタンや選択中の印の色は Assets の AccentColor が持つ。OS の部品にも届くため。
enum AppColor {
    /// 白い文字を載せる塗り。ダークの AccentColor は明るく、白い文字が読めない。
    static let prominentFill = Color(red: 0xC8 / 255, green: 0x42 / 255, blue: 0x24 / 255)

    /// カードの上の文字。カードは常に明るいので、ダークでも濃いまま使う。
    static let cardInk = Color(cardInkRGB)
    nonisolated static let cardInkRGB = OKLCH.RGB(red: 0x23 / 255, green: 0x18 / 255, blue: 0x15 / 255)

    static let highlight = Color(red: 0xFF / 255, green: 0xD3 / 255, blue: 0x4A / 255)
}

extension Color {
    init(_ rgb: OKLCH.RGB) {
        self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}
