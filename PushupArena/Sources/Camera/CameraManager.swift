import AVFoundation
import SwiftUI
import UIKit
import Vision

/// Runs the camera and Apple's on-device body-pose detection.
/// Every analysed frame is handed to `onPose` on the main thread.
final class CameraManager: NSObject, ObservableObject {
    enum Status: Equatable { case idle, running, denied, failed(String) }

    let session = AVCaptureSession()
    @Published private(set) var status: Status = .idle
    @Published private(set) var isFront: Bool

    var onPose: ((PoseFrame?) -> Void)?

    private let sessionQueue = DispatchQueue(label: "arena.camera.session")
    private let videoQueue = DispatchQueue(label: "arena.camera.video", qos: .userInitiated)
    private let videoOutput = AVCaptureVideoDataOutput()
    private let poseRequest = VNDetectHumanBodyPoseRequest()
    private var currentInput: AVCaptureDeviceInput?
    private var configured = false

    private weak var previewLayer: AVCaptureVideoPreviewLayer?
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var rotationObservation: NSKeyValueObservation?

    override init() {
        isFront = UserDefaults.standard.bool(forKey: SettingsKey.frontCamera)
        super.init()
    }

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            startSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if granted { self.startSession() } else { self.status = .denied }
                }
            }
        default:
            status = .denied
        }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
        rotationObservation = nil
        rotationCoordinator = nil
        if status == .running { status = .idle }
    }

    func switchCamera() {
        let front = !isFront
        isFront = front
        UserDefaults.standard.set(front, forKey: SettingsKey.frontCamera)
        sessionQueue.async {
            guard self.configured else { return }
            self.session.beginConfiguration()
            let old = self.currentInput
            if let old { self.session.removeInput(old) }
            if let device = Self.device(front: front),
               let input = try? AVCaptureDeviceInput(device: device),
               self.session.canAddInput(input) {
                self.session.addInput(input)
                self.currentInput = input
            } else if let old, self.session.canAddInput(old) {
                self.session.addInput(old)
            }
            self.session.commitConfiguration()
            self.applyMirroring(front: front)
            DispatchQueue.main.async { self.setupRotation() }
        }
    }

    /// Called by the preview view once its layer exists.
    func attachPreview(_ layer: AVCaptureVideoPreviewLayer) {
        previewLayer = layer
        if status == .running { setupRotation() }
    }

    // MARK: - Session setup (session queue)

    private func startSession() {
        let front = isFront
        sessionQueue.async {
            if !self.configured {
                if let error = self.configure(front: front) {
                    DispatchQueue.main.async { self.status = .failed(error) }
                    return
                }
            }
            if !self.session.isRunning { self.session.startRunning() }
            let running = self.session.isRunning
            DispatchQueue.main.async {
                if running {
                    self.status = .running
                    self.setupRotation()
                } else {
                    self.status = .failed("The camera could not start.")
                }
            }
        }
    }

    private func configure(front: Bool) -> String? {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
        guard let device = Self.device(front: front) ?? Self.device(front: !front) else {
            return "No camera found."
        }
        guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
            return "The camera is busy or unavailable."
        }
        session.addInput(input)
        currentInput = input

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
        guard session.canAddOutput(videoOutput) else { return "Could not read camera frames." }
        session.addOutput(videoOutput)
        configured = true
        applyMirroring(front: device.position == .front)
        return nil
    }

    private func applyMirroring(front: Bool) {
        guard let c = videoOutput.connection(with: .video), c.isVideoMirroringSupported else { return }
        c.automaticallyAdjustsVideoMirroring = false
        c.isVideoMirrored = front   // matches the (mirrored) front-camera preview
    }

    private static func device(front: Bool) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: front ? .front : .back)
    }

    // MARK: - Rotation (main thread)

    /// Keeps the preview and the analysed frames upright as the phone turns,
    /// and identical to each other so the skeleton lines up with the video.
    private func setupRotation() {
        guard let layer = previewLayer, let device = currentInput?.device else { return }
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: layer)
        rotationCoordinator = coordinator
        applyRotation(coordinator.videoRotationAngleForHorizonLevelPreview)
        rotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { [weak self] _, change in
            guard let angle = change.newValue else { return }
            DispatchQueue.main.async { self?.applyRotation(angle) }
        }
    }

    private func applyRotation(_ angle: CGFloat) {
        if let c = previewLayer?.connection, c.isVideoRotationAngleSupported(angle) {
            c.videoRotationAngle = angle
        }
        sessionQueue.async {
            if let c = self.videoOutput.connection(with: .video), c.isVideoRotationAngleSupported(angle) {
                c.videoRotationAngle = angle
            }
        }
    }
}

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let size = CGSize(width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer))
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])
        var frame: PoseFrame?
        do {
            try handler.perform([poseRequest])
            frame = PoseFrame.best(from: poseRequest.results ?? [], imageSize: size)
        } catch {
            frame = nil
        }
        DispatchQueue.main.async { [weak self] in self?.onPose?(frame) }
    }
}

/// Live camera picture. Uses aspect-fill, which `SkeletonOverlay` mirrors.
struct CameraPreview: UIViewRepresentable {
    let camera: CameraManager

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = .black
        view.previewLayer.session = camera.session
        view.previewLayer.videoGravity = .resizeAspectFill
        camera.attachPreview(view.previewLayer)
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}

/// Publishes the latest pose separately so only the skeleton redraws per frame.
final class PoseStream: ObservableObject {
    @Published var pose: PoseFrame?
}

struct SkeletonOverlay: View {
    @ObservedObject var stream: PoseStream
    var color: Color = Theme.you

    var body: some View {
        Canvas { ctx, size in
            guard let pose = stream.pose, pose.imageSize.width > 0, pose.imageSize.height > 0 else { return }
            let img = pose.imageSize
            let s = max(size.width / img.width, size.height / img.height)
            let ox = (size.width - img.width * s) / 2
            let oy = (size.height - img.height * s) / 2
            func map(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * s + ox, y: p.y * s + oy) }

            for (a, b) in PoseFrame.bones {
                guard let pa = pose[a], let pb = pose[b] else { continue }
                var path = Path()
                path.move(to: map(pa))
                path.addLine(to: map(pb))
                ctx.stroke(path, with: .color(color.opacity(0.85)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            }
            for p in pose.points.values {
                let m = map(p)
                ctx.fill(Path(ellipseIn: CGRect(x: m.x - 5, y: m.y - 5, width: 10, height: 10)), with: .color(.white))
            }
        }
        .allowsHitTesting(false)
    }
}
