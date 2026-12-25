import SwiftUI

/// 起動時に出すスプラッシュ。
///
/// マークは画像ではなく図形で描く。アイコン画像を別途持つと、
/// アイコンを変えたときに片方だけ古いまま残る。
struct SplashView: View {
    @State private var isVisible = false

    /// 現れる速さ。速すぎると点滅に見え、遅すぎると待たされた感が出る。
    private static let appearDuration: Duration = .milliseconds(600)

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [AppColor.brandTop, AppColor.brandBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                SplashMark()
                    .frame(width: 120, height: 120)

                Text(verbatim: "Cookory")
                    .appFont(.title1, weight: .semibold)
                    .foregroundStyle(.white)
            }
            .opacity(isVisible ? 1 : 0)
            .scaleEffect(isVisible ? 1 : 0.9)
        }
        .onAppear {
            withAnimation(.smooth(duration: 0.6)) { isVisible = true }
        }
        // 画面全体が 1 つの要素として読まれれば足りる。
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Cookory"))
    }
}
