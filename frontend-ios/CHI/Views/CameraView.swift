import AVFoundation
import SwiftUI

/// Full-screen camera that takes one photo and hands it back, with a flashlight (torch) toggle
/// that stays lit while the camera is open so a dim litter box is easier to see. The torch
/// choice is remembered for next time.
struct CameraView: View {
    let onCapture: (Data) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("cameraTorchOn") private var torchOn = false
    @State private var camera = CameraController()

    /// Whether this device has a back camera at all (false in the Simulator).
    static var isAvailable: Bool { CameraController.backCamera != nil }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch camera.state {
            case .starting:
                ProgressView().tint(.white)
            case .denied:
                message(
                    "Camera access is off",
                    detail: "Allow CHI to use the camera in Settings to take photos.",
                    action: ("Open Settings", {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    })
                )
            case .failed(let text):
                message("Camera unavailable", detail: text, action: nil)
            case .running:
                CameraPreview(session: camera.session)
                    .ignoresSafeArea()
            }

            VStack {
                HStack {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(.white)
                        .padding(12)
                    Spacer()
                    if camera.state == .running, camera.hasTorch {
                        Button {
                            torchOn.toggle()
                        } label: {
                            Image(systemName: torchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                                .font(.title2)
                                .foregroundStyle(torchOn ? .yellow : .white)
                                .frame(width: 48, height: 48)
                                .background(.black.opacity(0.4), in: Circle())
                        }
                        .accessibilityLabel(torchOn ? "Turn flashlight off" : "Turn flashlight on")
                        .padding(12)
                    }
                }
                Spacer()
                if camera.state == .running {
                    shutterButton.padding(.bottom, 24)
                }
            }
        }
        .statusBarHidden()
        .task { await camera.start(torch: torchOn) }
        .onDisappear { camera.stop() }
        .onChange(of: torchOn) { _, on in camera.setTorch(on) }
        .onChange(of: scenePhase) { _, phase in
            // The system turns the torch off while the app is in the background.
            if phase == .active { camera.setTorch(torchOn) }
        }
        .onChange(of: camera.captured) { _, data in
            guard let data else { return }
            onCapture(data)
            dismiss()
        }
    }

    private var shutterButton: some View {
        Button {
            camera.capture()
        } label: {
            ZStack {
                Circle().fill(.white).frame(width: 64, height: 64)
                Circle().stroke(.white, lineWidth: 4).frame(width: 78, height: 78)
            }
            .opacity(camera.capturing ? 0.5 : 1)
        }
        .disabled(camera.capturing)
        .accessibilityLabel("Take photo")
    }

    private func message(_ title: String, detail: String, action: (String, () -> Void)?) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "camera.fill").font(.largeTitle)
            Text(title).font(.headline)
            Text(detail).font(.subheadline).multilineTextAlignment(.center).opacity(0.8)
            if let action {
                Button(action.0, action: action.1).buttonStyle(.borderedProminent)
            }
        }
        .foregroundStyle(.white)
        .padding(32)
    }
}

/// Owns the capture session. Session work runs on a private queue, as AVFoundation asks.
@Observable
final class CameraController: NSObject, AVCapturePhotoCaptureDelegate {
    enum State: Equatable {
        case starting, running, denied
        case failed(String)
    }

    private(set) var state: State = .starting
    private(set) var hasTorch = false
    private(set) var capturing = false
    /// The last photo taken, as HEIC/JPEG data ready to upload.
    private(set) var captured: Data?

    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let output = AVCapturePhotoOutput()
    @ObservationIgnored private let queue = DispatchQueue(label: "chi.camera")
    @ObservationIgnored private var device: AVCaptureDevice?

    static var backCamera: AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
    }

    @MainActor
    func start(torch: Bool) async {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else { state = .denied; return }
        default:
            state = .denied
            return
        }
        guard let device = Self.backCamera,
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input), session.canAddOutput(output)
        else {
            state = .failed("This device has no usable camera.")
            return
        }
        self.device = device
        hasTorch = device.hasTorch && device.isTorchModeSupported(.on)

        await withCheckedContinuation { continuation in
            queue.async { [self] in
                session.beginConfiguration()
                session.sessionPreset = .photo
                session.addInput(input)
                session.addOutput(output)
                output.maxPhotoQualityPrioritization = .quality
                // The app is portrait-only, so shoot portrait.
                if let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
                    connection.videoRotationAngle = 90
                }
                session.commitConfiguration()
                session.startRunning()
                continuation.resume()
            }
        }
        state = .running
        setTorch(torch)
    }

    func stop() {
        queue.async { [self] in
            applyTorch(false)
            if session.isRunning { session.stopRunning() }
        }
    }

    func setTorch(_ on: Bool) {
        queue.async { [self] in applyTorch(on) }
    }

    private func applyTorch(_ on: Bool) {
        guard let device, device.hasTorch, session.isRunning || !on else { return }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if on, device.isTorchModeSupported(.on) {
                try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
            } else if device.isTorchModeSupported(.off) {
                device.torchMode = .off
            }
        } catch {
            // The torch is a convenience; a camera without it still works.
        }
    }

    @MainActor
    func capture() {
        guard state == .running, !capturing else { return }
        capturing = true
        queue.async { [self] in
            let settings = output.availablePhotoCodecTypes.contains(.hevc)
                ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
                : AVCapturePhotoSettings()
            // The torch (if on) lights the shot; a flash on top would only wash it out.
            settings.flashMode = .off
            output.capturePhoto(with: settings, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        DispatchQueue.main.async { [self] in
            capturing = false
            if let data { captured = data }
        }
    }
}

/// Live camera preview.
private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        if let connection = view.previewLayer.connection, connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}
