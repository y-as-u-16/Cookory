import Foundation
import PhotosUI
import SwiftUI

/// 画面遷移先。
///
/// Feature から別 Feature の View を直接生成せず、この Route を経由する。
/// 遷移先の型ではなく ID などの値だけを持つのは、Route を Hashable に保ち
/// NavigationStack の path に載せられるようにするため（ARCHITECTURE.md #39）。
enum AppRoute: Hashable, Sendable {
    /// 撮ったか選んだかした写真を記録にする。
    /// 撮った写真はまだどこにも保存されていないため、実体をそのまま渡す。
    case capture(CapturedPhotos)
    /// 写真をまとめて記録にする。空なら、開いてから写真を選ぶ。
    /// 選んだ写真は識別子が無いこともあるため、選択をそのまま渡す。
    case importPhotos([PhotosPickerItem])
    case cookbook
    case search
    case mealDetail(UUID)
    case dishDetail(UUID)
    case recipe(UUID)
    case calendar(Date)
    /// その日時を含む月のまとめ。
    case monthlySummary(Date)
    case settings
}
