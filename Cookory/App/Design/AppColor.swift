import SwiftUI

/// アプリの色。画面ごとに値を書かず、ここから使う。
///
/// ボタンや選択中の印の色は Assets の AccentColor が持つ。OS の部品にも届くため。
enum AppColor {
    /// 白い文字を載せる塗り。ダークの AccentColor は明るく、白い文字が読めない。
    static let prominentFill = Color(hex: 0xC84224)

    /// カードの上の文字。カードは常に明るいので、ダークでも濃いまま使う。
    static let cardInk = Color(cardInkRGB)
    nonisolated static let cardInkRGB = OKLCH.RGB(red: 0x23 / 255, green: 0x18 / 255, blue: 0x15 / 255)

    /// 履歴の道のりに添える黄色。文字には使わない。
    static let highlight = Color(hex: 0xFFD34A)

    /// アプリアイコンの背景の上端と下端。
    static let brandTop = Color(hex: 0xED885C)
    static let brandBottom = Color(hex: 0xC14A30)
}

extension Color {
    init(_ rgb: OKLCH.RGB) {
        self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    nonisolated init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double(hex >> 16 & 0xFF) / 255,
            green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
