import SwiftUI

/// 共有シート。画像のプレビューを添えて渡す。
struct ShareSheetView: View {
    let image: ShareImage
    /// 画像が何のものか。VoiceOver で読み上げる。
    let description: Text

    var body: some View {
        VStack(spacing: 20) {
            if let uiImage = UIImage(data: image.data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 420)
                    .clipShape(RoundedRectangle(cornerRadius: CornerRadius.hero))
                    .accessibilityLabel(description)
            }
            ShareLink(item: image, preview: SharePreview("Cookory")) {
                Label(L10n.dishShare, systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.glassProminent)
            .tint(AppColor.prominentFill)
        }
        .padding()
        .presentationDetents([.large])
    }
}
