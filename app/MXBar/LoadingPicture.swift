import AVFoundation
import CoreImage
import ImageIO
import UniformTypeIdentifiers

/// Takes one frame from the camera, as it came, when asked. Frames only reach
/// it while it's waiting for one.
final class FrameTap: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let lock = NSCondition()
    private var newest: CMSampleBuffer?

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        lock.withLock {
            newest = sampleBuffer
            lock.signal()
        }
    }

    /// The next frame to come, waiting no longer than `seconds` for it.
    func nextFrame(within seconds: TimeInterval) -> CMSampleBuffer? {
        let deadline = Date(timeIntervalSinceNow: seconds)
        return lock.withLock {
            newest = nil
            while newest == nil, lock.wait(until: deadline) {}
            defer { newest = nil }
            return newest
        }
    }
}

/// The picture shown while the camera starts: one frame the owner chose to
/// take, blurred until it's only the shape of someone at their desk. It's
/// blurred before it's saved, so the sharp frame is never kept.
enum LoadingPicture {
    /// The longest side of the saved picture, in pixels.
    private static let longestSide: CGFloat = 640
    /// The blur's radius, in the saved picture's pixels.
    private static let blur: CGFloat = 14

    /// Where it's saved: MXBar's own folder in Application Support.
    private static var file: URL? {
        guard let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
              let id = Bundle.main.bundleIdentifier else { return nil }
        return folder.appending(path: id).appending(path: "loading-picture.jpg")
    }

    static func saved() -> CGImage? {
        guard let file, let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// Blurs `frame`, saves it over any earlier one, and returns it.
    static func make(from frame: CMSampleBuffer) -> CGImage? {
        guard let sharp = picture(in: frame) else { return nil }
        let scale = min(1, longestSide / max(sharp.extent.width, sharp.extent.height))
        let small = sharp.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let blurred = small.clampedToExtent().applyingGaussianBlur(sigma: blur).cropped(to: small.extent)
        guard let image = CIContext().createCGImage(blurred, from: small.extent) else { return nil }
        save(image)
        return image
    }

    static func remove() {
        guard let file else { return }
        try? FileManager.default.removeItem(at: file)
    }

    private static func picture(in frame: CMSampleBuffer) -> CIImage? {
        if let pixels = CMSampleBufferGetImageBuffer(frame) { return CIImage(cvPixelBuffer: pixels) }
        // A compressed frame, as the camera sends its largest sizes.
        guard let block = CMSampleBufferGetDataBuffer(frame), let data = try? block.dataBytes() else { return nil }
        return CIImage(data: data)
    }

    private static func save(_ image: CGImage) {
        guard let file else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let destination = CGImageDestinationCreateWithURL(
            file as CFURL, UTType.jpeg.identifier as CFString, 1, nil
        ) else { return }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
    }
}
