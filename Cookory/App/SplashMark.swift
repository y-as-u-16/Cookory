import SwiftUI

/// アプリアイコンと同じ「湯気の立つ料理の本」。
///
/// 寸法と色はアイコンの画像から測った値。本の一辺を 1 とした割合で置く。
struct SplashMark: View {
    private enum Ink {
        static let page = Color(hex: 0xFDF4E7)
        static let spine = Color(hex: 0xE7C8AB)
        static let plate = Color(hex: 0xEFDBC3)
        static let food = Color(hex: 0xE7724A)
        static let steam = Color(hex: 0xE7A77B)
        static let line = Color(hex: 0xDBC7B0)
    }

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)

            ZStack {
                HStack(spacing: 0) {
                    Ink.spine.frame(width: side * 0.16)
                    Ink.page
                }
                .clipShape(RoundedRectangle(cornerRadius: side * 0.08, style: .continuous))

                Ellipse().fill(Ink.plate)
                    .frame(width: side * 0.68, height: side * 0.45)
                    .position(x: side * 0.575, y: side * 0.51)
                Ellipse().fill(Ink.food)
                    .frame(width: side * 0.45, height: side * 0.28)
                    .position(x: side * 0.575, y: side * 0.5)
                Capsule().fill(Ink.line)
                    .frame(width: side * 0.51, height: side * 0.055)
                    .position(x: side * 0.615, y: side * 0.825)

                ForEach([0.475, 0.675], id: \.self) { x in
                    Steam()
                        .stroke(Ink.steam, style: StrokeStyle(lineWidth: side * 0.065, lineCap: .round))
                        .frame(width: side * 0.05, height: side * 0.17)
                        .position(x: side * x, y: side * 0.165)
                }
            }
            .frame(width: side, height: side)
        }
    }
}

private struct Steam: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addCurve(
            to: CGPoint(x: rect.midX, y: rect.maxY),
            control1: CGPoint(x: rect.maxX + rect.width, y: rect.minY + rect.height * 0.45),
            control2: CGPoint(x: rect.minX - rect.width, y: rect.minY + rect.height * 0.55)
        )
        return path
    }
}
