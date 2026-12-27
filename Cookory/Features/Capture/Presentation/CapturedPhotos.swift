import Foundation
import PhotosUI
import SwiftUI

/// 撮ったか選んだかして、これから記録にする写真。
struct CapturedPhotos: Hashable, Sendable {
    enum Source: Hashable, Sendable {
        case camera([Data])
        case library([PhotosPickerItem])
    }

    /// 保存に失敗したあと同じ写真を選び直しても、別のものとして保存をやり直す。
    let id = UUID()
    let source: Source

    /// 記録する日。nil なら今日の記録にする。
    let day: Date?
}
