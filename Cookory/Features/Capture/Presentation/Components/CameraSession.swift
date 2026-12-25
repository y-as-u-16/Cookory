@preconcurrency import AVFoundation
import Observation

/// 連続撮影のためのカメラセッション。
///
/// `UIImagePickerController` は 1 枚撮ると必ず閉じるため使えない。
/// 1 回の食卓で何品も並ぶことは珍しくなく、そのたびにカメラを開き直すのは
/// 「記録するときは極限までシンプルに」に反する。
@MainActor
@Observable
final class CameraSession {
    enum Status: Equatable {
        case idle
        case running
        case denied
        case unavailable
    }

    private(set) var status: Status = .idle

    let shots: CameraShots

    /// `AVCaptureSession` はスレッドセーフではない。設定・開始・停止・撮影を
    /// すべてこの 1 本に載せて直列化する。
    @ObservationIgnored private let queue = DispatchQueue(label: "app.cookory.camera.session")

    @ObservationIgnored nonisolated(unsafe) let session = AVCaptureSession()
    @ObservationIgnored nonisolated(unsafe) private let output = AVCapturePhotoOutput()
    @ObservationIgnored private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    @ObservationIgnored private var delegate: PhotoCaptureDelegate?

    private static let captureTimeout: Duration = .seconds(10)

    /// カメラが使えるか。シミュレータでは false。
    /// 権限の可否はここでは分からないため、開いてから `denied` で伝える。
    static var isAvailable: Bool {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil
    }

    init(limit: Int) {
        shots = CameraShots(limit: limit)
    }

    var canCapture: Bool { status == .running && shots.canCapture }

    func start() async {
        guard status == .idle else { return }

        guard await Self.requestAccess() else {
            status = .denied
            return
        }

        guard let device = await configure() else {
            status = .unavailable
            return
        }

        // 端末の向きを撮影の向きに反映するため、プレビューではなく水平基準で取る。
        rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        status = .running
        await run { $0.startRunning() }
    }

    func capture() async {
        guard canCapture else { return }
        await shots.capture { await takePhoto() }
    }

    private func takePhoto() async -> Data? {
        applyRotation()

        let settings = AVCapturePhotoSettings()
        // 連続撮影では 1 枚あたりの待ち時間が体感に直結する。
        settings.photoQualityPrioritization = .speed

        let output = output
        return await withCheckedContinuation { continuation in
            let delegate = PhotoCaptureDelegate { continuation.resume(returning: $0) }
            // AVCapturePhotoOutput は delegate を保持しないため、
            // 撮影が終わるまでこちらで生かしておく必要がある。
            self.delegate = delegate
            queue.async { output.capturePhoto(with: settings, delegate: delegate) }
            // 通知が届かないと「完了」が押せないままになり、撮れていた写真まで保存できない。
            Task {
                try? await Task.sleep(for: Self.captureTimeout)
                delegate.finish(nil)
            }
        }
    }

    func stop() async {
        guard status == .running else { return }
        status = .idle
        await run { $0.stopRunning() }
    }

    /// 撮影の向きを合わせる。設定しないと端末を縦に構えても横倒しで保存される。
    private func applyRotation() {
        guard let angle = rotationCoordinator?.videoRotationAngleForHorizonLevelCapture,
              let connection = output.connection(with: .video),
              connection.isVideoRotationAngleSupported(angle) else { return }
        connection.videoRotationAngle = angle
    }

    private func configure() async -> AVCaptureDevice? {
        guard let device = AVCaptureDevice.default(
            .builtInWideAngleCamera, for: .video, position: .back
        ) else { return nil }

        let output = output
        let succeeded = await run { session -> Bool in
            session.beginConfiguration()
            defer { session.commitConfiguration() }

            session.sessionPreset = .photo

            guard let input = try? AVCaptureDeviceInput(device: device),
                  session.canAddInput(input),
                  session.canAddOutput(output) else { return false }

            session.addInput(input)
            session.addOutput(output)
            return true
        }

        return succeeded ? device : nil
    }

    /// セッションへの操作を専用キューへ載せる。メインスレッドを止めないため。
    private func run<T: Sendable>(_ work: @escaping @Sendable (AVCaptureSession) -> T) async -> T {
        let session = session
        return await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work(session)) }
        }
    }

    private static func requestAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .video)
        default:
            return false
        }
    }
}

/// 1 回ぶんの撮影完了を待つ。
///
/// 撮影が中断されると `didFinishProcessingPhoto` は呼ばれず
/// `didFinishCaptureFor` だけが届く。打ち切りも含め、どれが先でも一度だけ返す。
private nonisolated final class PhotoCaptureDelegate: NSObject, @unchecked Sendable, AVCapturePhotoCaptureDelegate {
    /// AVFoundation は隔離を知らない任意のスレッドから delegate を呼ぶ。
    private let lock = NSLock()
    private var onFinish: (@Sendable (Data?) -> Void)?

    init(onFinish: @escaping @Sendable (Data?) -> Void) {
        self.onFinish = onFinish
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        // ImageStorage が向きを補正するため、ここでは JPEG にするだけでよい。
        finish(error == nil ? photo.fileDataRepresentation() : nil)
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: Error?
    ) {
        finish(nil)
    }

    /// continuation の二重 resume はクラッシュになる。必ず一度で止める。
    func finish(_ data: Data?) {
        lock.lock()
        let callback = onFinish
        onFinish = nil
        lock.unlock()

        callback?(data)
    }
}
