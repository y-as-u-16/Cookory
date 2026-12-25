import SwiftUI

extension View {
    /// アプリ全体に掛けた文字は特大サイズのままバーにも届き、アイコンの上下が欠ける。
    func barItemTypeSize() -> some View {
        appFont(.body).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}
