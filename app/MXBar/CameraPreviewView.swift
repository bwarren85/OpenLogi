import AVFoundation
import AppKit
import SwiftUI

/// The live preview with its states: asks for Camera access, says when the
/// Brio is missing, and draws the optional framing grid. Starts the shared
/// session while on screen. Until there's a picture, and once it stops, a
/// soft placeholder stands in for it.
struct LivePreview: View {
    @Environment(CameraPreview.self) private var preview
    @Environment(\.showsLivePreview) private var isShowing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var gravity: AVLayerVideoGravity = .resizeAspect
    @State private var seat = Seat()

    /// How long the picture takes to come up over the placeholder.
    static let crossFade: TimeInterval = 0.3

    /// This view's share of the preview, taken and given back once each.
    @MainActor private final class Seat {
        private var isTaken = false

        func set(_ taken: Bool, in preview: CameraPreview) {
            guard taken != isTaken else { return }
            isTaken = taken
            taken ? preview.attach() : preview.detach()
        }
    }

    var body: some View {
        let isRunning = preview.status == .running
        ZStack {
            let isWaiting = preview.status == .starting || preview.status == .idle
            PreviewPlaceholder(showsSymbol: isWaiting && preview.lastPicture == nil)
            if isWaiting || isRunning, let picture = preview.lastPicture {
                // How it last looked, a little out of focus so it reads as
                // loading and isn't taken for live. It
                // stays under the live picture, whose layer is clear until
                // its first frame, a moment after the camera says it's running.
                Image(decorative: picture, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: gravity == .resizeAspectFill ? .fill : .fit)
                    .scaleEffect(x: preview.mirrored ? -1 : 1)
                    .blur(radius: 1.5, opaque: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            }
            // Always here, clear until there's a picture, so it's the same
            // layer as the camera comes and goes.
            PreviewLayer(session: preview.session, isRunning: isRunning, mirrored: preview.mirrored, gravity: gravity)
                .opacity(isRunning ? 1 : 0)
                .animation(reduceMotion ? nil : .easeOut(duration: Self.crossFade), value: isRunning)
            if preview.showsGrid, preview.status == .running {
                ThirdsGrid()
                    .stroke(.white.opacity(0.35), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            overlay
        }
        .onAppear { seat.set(isShowing, in: preview) }
        .onChange(of: isShowing) { _, isShowing in seat.set(isShowing, in: preview) }
        .onDisappear { seat.set(false, in: preview) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Camera preview")
    }

    @ViewBuilder private var overlay: some View {
        switch preview.status {
        case .idle, .starting, .running:
            EmptyView()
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

extension EnvironmentValues {
    /// Off lets go of the camera while a `LivePreview` is still on screen, as
    /// the menu bar panel is while it fades out.
    @Entry var showsLivePreview = true
}

/// Where the picture will be: a dark grey, lighter at the top, in light and
/// dark mode alike since the picture and the messages over it are the same in
/// both.
struct PreviewPlaceholder: View {
    let showsSymbol: Bool

    var body: some View {
        LinearGradient(colors: [Color(white: 0.27), Color(white: 0.17)], startPoint: .top, endPoint: .bottom)
            .overlay {
                if showsSymbol {
                    Image(systemName: "web.camera")
                        .font(.largeTitle.weight(.light))
                        .foregroundStyle(.white.opacity(0.25))
                }
            }
            .accessibilityHidden(true)
    }
}

struct PreviewMessage: View {
    let title: String
    var detail: String?
    let systemImage: String
    var action: (String, () -> Void)?

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(.white.opacity(0.7))
                .accessibilityHidden(true)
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
        .clearOfPanels()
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
struct PreviewLayer: NSViewRepresentable {
    let session: AVCaptureSession
    /// Each start of the session is given a new layer: one that was there
    /// before the session had its picture draws it small in its frame.
    let isRunning: Bool
    let mirrored: Bool
    let gravity: AVLayerVideoGravity

    func makeNSView(context: Context) -> PreviewLayerView {
        PreviewLayerView(session: session)
    }

    func updateNSView(_ view: PreviewLayerView, context: Context) {
        view.isRunning = isRunning
        view.gravity = gravity
        view.mirrored = mirrored
    }
}

final class PreviewLayerView: NSView {
    private let session: AVCaptureSession
    private var previewLayer: AVCaptureVideoPreviewLayer?

    var isRunning = false {
        didSet { if isRunning != oldValue { renew() } }
    }

    var gravity: AVLayerVideoGravity = .resizeAspect {
        didSet { previewLayer?.videoGravity = gravity }
    }

    var mirrored = true {
        didSet { applyMirroring() }
    }

    init(session: AVCaptureSession) {
        self.session = session
        super.init(frame: .zero)
        layer = CALayer()
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used from a nib") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer?.frame = bounds
        CATransaction.commit()
    }

    /// A layer for this run of the session, or none while it isn't running.
    private func renew() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let old = previewLayer {
            old.removeFromSuperlayer()
            previewLayer = nil
            // Leaving a session that's stopping waits for it, some 0.4 s, so
            // that's done off the main thread, where it held up the panel's
            // closing. The layer is out of the view by then.
            nonisolated(unsafe) let leaving = old
            DispatchQueue.global(qos: .utility).async { leaving.session = nil }
        }
        CATransaction.commit()
        // Joining a running session can hold the main thread for a moment, so
        // it waits until what's showing this view is on screen.
        if isRunning { DispatchQueue.main.async { [weak self] in self?.attach() } }
    }

    private func attach() {
        guard isRunning, previewLayer == nil else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let fresh = AVCaptureVideoPreviewLayer(session: session)
        fresh.videoGravity = gravity
        fresh.frame = bounds
        fresh.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        layer?.addSublayer(fresh)
        previewLayer = fresh
        applyMirroring()
        CATransaction.commit()
    }

    private func applyMirroring() {
        guard let connection = previewLayer?.connection, connection.isVideoMirroringSupported else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = mirrored
    }
}
