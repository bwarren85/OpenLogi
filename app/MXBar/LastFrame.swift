import AVFoundation
import CoreImage
import ImageIO

/// Holds the newest frame the camera sent, as it came, so that when the
/// preview stops there's a picture of how it last looked. Nothing is decoded
/// or copied until `image()` is asked for, and nothing is written to disk.
final class LastFrame: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    /// The longest side of the picture made, in pixels.
    private static let longestSide = 1280

    private let lock = NSLock()
    private var newest: CMSampleBuffer?

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        lock.withLock { newest = sampleBuffer }
    }

    /// The newest frame as a small picture, then forgotten: `nil` if none has
    /// come since the last one was taken.
    func image() -> CGImage? {
        let frame = lock.withLock {
            defer { newest = nil }
            return newest
        }
        guard let frame else { return nil }
        if let pixels = CMSampleBufferGetImageBuffer(frame) {
            let picture = CIImage(cvPixelBuffer: pixels)
            let scale = min(1, CGFloat(Self.longestSide) / max(picture.extent.width, picture.extent.height))
            let small = picture.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            return CIContext().createCGImage(small, from: small.extent)
        }
        // A compressed frame, as the camera sends its largest sizes.
        guard let block = CMSampleBufferGetDataBuffer(frame), let data = try? block.dataBytes(),
              let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.longestSide,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
