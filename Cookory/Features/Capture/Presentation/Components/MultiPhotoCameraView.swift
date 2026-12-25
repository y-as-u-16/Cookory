import SwiftUI
import UIKit

/// 続けて何枚でも撮れるカメラ画面。
///
/// 撮っても閉じない。1 回の食卓に何品も並ぶため、
/// 写真ライブラリから複数枚選ぶのと同じ枚数を撮影でも残せるようにする。
struct MultiPhotoCameraView: View {
    @Environment(\.openURL) private var openURL
    @State private var session: CameraSession

    private let onFinish: ([Data]) -> Void
    private let onChooseFromLibrary: () -> Void
    private let onCancel: () -> Void

    init(
        limit: Int,
        onFinish: @escaping ([Data]) -> Void,
        onChooseFromLibrary: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        _session = State(wrappedValue: CameraSession(limit: limit))
        self.onFinish = onFinish
        self.onChooseFromLibrary = onChooseFromLibrary
        self.onCancel = onCancel
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            content
        }
        // Reduce Transparency で Material は不透明化する。Light のままだと
        // 白い面に白文字が乗って消えるため、この画面だけ暗色に倒す。
        .environment(\.colorScheme, .dark)
        .task { await session.start() }
        // 「完了」以外の経路でも確実に止める。回したままだと
        // プライバシーインジケータが点き続け、電池も減る。
        .onDisappear { Task { await session.stop() } }
    }

    @ViewBuilder
    private var content: some View {
        switch session.status {
        case .idle:
            ProgressView().tint(.white)
        case .running:
            camera
        case .denied:
            message(L10n.cameraPermissionDenied) {
                Button(String(localized: L10n.cameraOpenSettings), action: openSettings)
                    .buttonStyle(.borderedProminent)
                    .tint(AppColor.prominentFill)
            }
        case .unavailable:
            message(L10n.cameraUnavailable)
        }
    }

    private var camera: some View {
        VStack(spacing: 0) {
            CameraPreviewView(session: session.session)
                .ignoresSafeArea(edges: .top)
                .overlay(alignment: .topTrailing) { counter }
                .overlay(alignment: .bottom) { if !session.shots.hasCaptured { libraryButton.padding() } }
            controls
        }
    }

    private var libraryButton: some View {
        Button(action: onChooseFromLibrary) {
            Label(L10n.captureChoosePhoto, systemImage: "photo.on.rectangle.angled")
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
        }
        .buttonStyle(.glass)
        .foregroundStyle(.white)
        .opacity(session.shots.canChooseFromLibrary ? 1 : 0.4)
        .disabled(!session.shots.canChooseFromLibrary)
    }

    private var counter: some View {
        Text(L10n.cameraCount(session.shots.captured.count, session.shots.limit))
            .appFont(.footnote, weight: .semibold, monospacedDigits: true)
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            // 黒の半透明はプレビュー映像を潰す。Glass なら背景が透ける。
            .glassEffect(.regular, in: .capsule)
            .padding()
            // 撮影の結果は視覚でしか返らない。何枚撮れたかを読み上げさせる。
            .accessibilityAddTraits(.updatesFrequently)
    }

    private var controls: some View {
        VStack(spacing: 16) {
            thumbnails
            HStack {
                Button(String(localized: L10n.cameraCancel), action: onCancel)
                    .foregroundStyle(.white)
                Spacer()
                shutter
                Spacer()
                Button(String(localized: L10n.cameraDone), action: finish)
                    .appFont(.body, weight: .semibold)
                    // 固定色のグレーは Increase Contrast でも変化せず、
                    // 押せるかどうかが色だけの差になる。
                    .foregroundStyle(.white)
                    .opacity(session.shots.canFinish ? 1 : 0.4)
                    .disabled(!session.shots.canFinish)
            }
            .padding(.horizontal, 24)
        }
        .padding(.vertical, 20)
        // 操作部は Functional Layer。黒ベタで塞がず映像の上に浮かせる。
        .background(.ultraThinMaterial)
    }

    private var shutter: some View {
        Button {
            Task { await session.capture() }
        } label: {
            Circle()
                .strokeBorder(.white, lineWidth: 4)
                .frame(width: 72, height: 72)
                .overlay {
                    Circle()
                        .fill(.white)
                        .opacity(session.canCapture ? 1 : 0.4)
                        .frame(width: 58, height: 58)
                }
        }
        .disabled(!session.canCapture)
        .accessibilityLabel(Text(L10n.cameraShutter))
    }

    @ViewBuilder
    private var thumbnails: some View {
        if session.shots.hasCaptured {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(session.shots.captured) { shot in
                        Image(uiImage: shot.thumbnail)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 56, height: 56)
                            .clipShape(RoundedRectangle(cornerRadius: CornerRadius.thumbnail, style: .continuous))
                    }

                    Button(action: session.shots.undoLast) {
                        Label(L10n.cameraUndo, systemImage: "arrow.uturn.backward")
                            // 枠が 56pt 固定なので、Dynamic Type に追従させると
                            // アイコンがはみ出してクリップされる。
                            .font(.system(size: 20))
                            .labelStyle(.iconOnly)
                            .frame(width: 56, height: 56)
                            .glassEffect(.regular, in: .rect(cornerRadius: CornerRadius.thumbnail))
                            .foregroundStyle(.white)
                    }
                    .accessibilityLabel(Text(L10n.cameraUndo))
                }
                .padding(.horizontal, 24)
            }
            .frame(height: 56)
        }
    }

    private func message(
        _ text: LocalizedStringResource,
        @ViewBuilder action: () -> some View = { EmptyView() }
    ) -> some View {
        VStack(spacing: 16) {
            Text(text)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            action()
            libraryButton
            Button(String(localized: L10n.cameraCancel), action: onCancel)
                .foregroundStyle(.white)
        }
        .padding()
    }

    private func finish() {
        onFinish(session.shots.captured.map(\.data))
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }
}
