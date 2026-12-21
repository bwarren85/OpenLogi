import AVFoundation
import AppKit
import SwiftUI

/// The live preview with its states: asks for Camera access, says when the
/// Brio is missing, and draws the optional framing grid. Starts the shared
/// session while on screen.
struct LivePreview: View {
    @Environment(CameraPreview.self) private var preview
    var gravity: AVLayerVideoGravity = .resizeAspect

    var body: some View {
        ZStack {
            Color.black
            if preview.status == .running || preview.status == .starting {
                PreviewLayer(session: preview.session, mirrored: preview.mirrored, gravity: gravity)
            }
            if preview.showsGrid, preview.status == .running {
                ThirdsGrid()
                    .stroke(.white.opacity(0.35), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            overlay
        }
        .onAppear { preview.attach() }
        .onDisappear { preview.detach() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Camera preview")
    }

    @ViewBuilder private var overlay: some View {
        switch preview.status {
        case .idle, .running:
            EmptyView()
        case .starting:
            ProgressView().controlSize(.small).tint(.white)
        case .needsAccess:
            PreviewMessage(
                title: "MXBar needs Camera access to show a preview",
                systemImage: "web.camera",
                action: ("Allow Camera Access…", preview.requestAccess))
        case .denied:
            PreviewMessage(
                title: "Camera access is off for MXBar",
                detail: "Turn it on in System Settings › Privacy & Security › Camera.",
                systemImage: "video.slash",
                action: ("Open Privacy Settings…", openCameraPrivacy))
        case .unavailable:
            PreviewMessage(title: "The MX Brio isn't connected", systemImage: "web.camera")
        case .failed(let message):
            PreviewMessage(title: "The preview couldn't start", detail: message,
                           systemImage: "exclamationmark.triangle")
        }
    }

    private func openCameraPrivacy() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }
}

private struct PreviewMessage: View {
    let title: String
    var detail: String?
    let systemImage: String
    var action: (String, () -> Void)?

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(.white.opacity(0.7))
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
            if let detail {
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.75))
            }
            if let (label, perform) = action {
                Button(label, action: perform)
                    .padding(.top, 4)
            }
        }
        .multilineTextAlignment(.center)
        .padding()
    }
}

/// Rule-of-thirds lines.
private struct ThirdsGrid: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for third in [1.0 / 3, 2.0 / 3] {
            let x = rect.minX + rect.width * third
            let y = rect.minY + rect.height * third
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }
}

/// Hosts an `AVCaptureVideoPreviewLayer` on the shared session.
private struct PreviewLayer: NSViewRepresentable {
    let session: AVCaptureSession
    let mirrored: Bool
    let gravity: AVLayerVideoGravity

    func makeNSView(context: Context) -> PreviewLayerView {
        PreviewLayerView(session: session)
    }

    func updateNSView(_ view: PreviewLayerView, context: Context) {
        view.previewLayer.videoGravity = gravity
        view.mirrored = mirrored
    }
}

private final class PreviewLayerView: NSView {
    let previewLayer: AVCaptureVideoPreviewLayer

    var mirrored = true {
        didSet { applyMirroring() }
    }

    init(session: AVCaptureSession) {
        previewLayer = AVCaptureVideoPreviewLayer(session: session)
        super.init(frame: .zero)
        wantsLayer = true
        layer = CALayer()
        layer?.addSublayer(previewLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used from a nib") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.frame = bounds
        CATransaction.commit()
        // The connection exists once the session has its input.
        applyMirroring()
    }

    private func applyMirroring() {
        guard let connection = previewLayer.connection, connection.isVideoMirroringSupported else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = mirrored
    }
}
