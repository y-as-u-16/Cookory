import SwiftUI

/// fullScreenCover(item:) に渡すための包み。UUID をそのまま
/// Identifiable にすると、アプリ全体の UUID に影響が及ぶ。
struct ZoomedPhoto: Identifiable {
    let id: UUID
    let label: LocalizedStringResource
}

/// 写真 1 枚を全画面で見る。広げる、動かす、2 回押して広げる・戻す。
struct PhotoViewer: View {
    let photo: ZoomedPhoto
    let onClose: () -> Void

    /// VoiceOver の拡大・縮小 1 回ぶんの倍率。
    private static let zoomStep: CGFloat = 1.5

    @State private var zoom = PhotoZoom()
    @State private var photoSize: CGSize = .zero
    @State private var lastMagnification: CGFloat = 1
    @State private var lastTranslation: CGSize = .zero
    /// 着信などで操作が打ち切られると onEnded は呼ばれない。GestureState なら必ず戻る。
    @GestureState private var isPinching = false
    @GestureState private var isDragging = false

    var body: some View {
        GeometryReader { proxy in
            PhotoImageView(photoID: photo.id, size: .full, contentMode: .fit)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { photoSize = $0 }
                .scaleEffect(zoom.scale)
                .offset(zoom.offset)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(doubleTap(in: proxy.size))
                .simultaneousGesture(pinch(in: proxy.size))
                .simultaneousGesture(drag(in: proxy.size))
                // 端末を回したときと写真が届いたときは、動かせる範囲が変わる。
                .onChange(of: [proxy.size, photoSize]) { zoom = PhotoZoom() }
                .accessibilityElement()
                .accessibilityLabel(Text(photo.label))
                .accessibilityAddTraits(.isImage)
                .accessibilityZoomAction { action in
                    zoom = zoom.magnified(
                        by: action.direction == .zoomIn ? Self.zoomStep : 1 / Self.zoomStep,
                        around: .zero, photo: photoSize, in: proxy.size
                    )
                }
        }
        .background { Color.black.ignoresSafeArea() }
        .overlay(alignment: .topTrailing) { closeButton }
        .accessibilityAction(.escape, onClose)
        // 背景がいつも黒いので、写真が読めないときの印を明るい色で出す。
        .environment(\.colorScheme, .dark)
        .onChange(of: isPinching) { if !isPinching { lastMagnification = 1 } }
        .onChange(of: isDragging) { if !isDragging { lastTranslation = .zero } }
    }

    private var closeButton: some View {
        Button(action: onClose) {
            Image(systemName: "xmark.circle.fill")
                .appFont(.title1)
                .symbolRenderingMode(.palette)
                // 白い写真を広げても、ボタンが埋もれないようにする。
                .foregroundStyle(.white, .black.opacity(0.55))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(8)
        .accessibilityLabel(Text(L10n.commonClose))
    }

    private func doubleTap(in container: CGSize) -> some Gesture {
        SpatialTapGesture(count: 2).onEnded { value in
            withAnimation(.snappy) {
                zoom = zoom.toggled(
                    around: fromCenter(value.location, in: container), photo: photoSize, in: container
                )
            }
        }
    }

    private func pinch(in container: CGSize) -> some Gesture {
        MagnifyGesture()
            .updating($isPinching) { _, state, _ in state = true }
            .onChanged { value in
                zoom = zoom.magnified(
                    by: value.magnification / lastMagnification,
                    around: fromCenter(value.startLocation, in: container),
                    photo: photoSize, in: container
                )
                lastMagnification = value.magnification
            }
    }

    private func drag(in container: CGSize) -> some Gesture {
        DragGesture()
            .updating($isDragging) { _, state, _ in state = true }
            .onChanged { value in
                // 広げている最中は指の動きも伝わり、写真がずれていく。
                if !isPinching {
                    zoom = zoom.moved(
                        by: CGSize(
                            width: value.translation.width - lastTranslation.width,
                            height: value.translation.height - lastTranslation.height
                        ),
                        photo: photoSize, in: container
                    )
                }
                lastTranslation = value.translation
            }
    }

    private func fromCenter(_ point: CGPoint, in container: CGSize) -> CGPoint {
        CGPoint(x: point.x - container.width / 2, y: point.y - container.height / 2)
    }
}
