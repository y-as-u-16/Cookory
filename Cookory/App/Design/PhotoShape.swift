import SwiftUI

/// 写真を切り抜く角丸の四角。縦横の比は、置いた場所の形のまま変えない。
nonisolated struct PhotoShape: InsettableShape {
    private var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        RoundedRectangle(
            cornerRadius: CornerRadius.photo(side: min(rect.width, rect.height)), style: .continuous
        )
        .inset(by: inset)
        .path(in: rect)
    }

    func inset(by amount: CGFloat) -> PhotoShape {
        var shape = self
        shape.inset += amount
        return shape
    }
}
