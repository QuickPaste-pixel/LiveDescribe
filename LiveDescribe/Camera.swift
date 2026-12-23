import AVFoundation
import CoreImage
import ImageIO
import QuartzCore

/// One picture, with the moment it was taken on the `CACurrentMediaTime` clock.
struct Frame {
    let jpeg: Data
    let capturedAt: TimeInterval
}

protocol FrameSource: AnyObject {
    func start() async throws
    func stop()
    func capture() async throws -> Frame
}

enum CameraError: LocalizedError {
    case notAllowed, unavailable, noPicture

    var errorDescription: String? {
        switch self {
        case .notAllowed: return "Camera access is off. Turn it on for LiveDescribe in the iPhone's Settings."
        case .unavailable: return "The camera is not available."
        case .noPicture: return "The camera is not giving pictures."
        }
    }
}

/// The back camera. All mutable state is only touched on `queue`.
final class Camera: NSObject, FrameSource, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private static let framesToCompare = 3
    private static let longestSide: CGFloat = 1024

    private let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "camera")
    private let context = CIContext()
    private var configured = false
    private var readyAt: TimeInterval = 0
    private var waiting: CheckedContinuation<Frame, Error>?
    private var request = 0
    private var best: Frame?
    private var seen = 0

    func start() async throws {
        guard await AVCaptureDevice.requestAccess(for: .video) else { throw CameraError.notAllowed }
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    try self.configure()
                    self.session.startRunning()
                    // The first pictures are often dark or blurred while the camera adjusts.
                    self.readyAt = CACurrentMediaTime() + 0.5
                    done.resume()
                } catch {
                    done.resume(throwing: error)
                }
            }
        }
    }

    func stop() {
        queue.async {
            self.session.stopRunning()
            self.finish(.failure(CancellationError()))
        }
    }

    /// Returns the sharpest of the next few pictures, never an old one.
    func capture() async throws -> Frame {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                self.finish(.failure(CancellationError()))
                self.request += 1
                self.waiting = continuation
                self.best = nil
                self.seen = 0
                let current = self.request
                self.queue.asyncAfter(deadline: .now() + 5) {
                    if self.request == current { self.finish(.failure(CameraError.noPicture)) }
                }
            }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CACurrentMediaTime()
        guard waiting != nil, now >= readyAt,
              let pixels = CMSampleBufferGetImageBuffer(sampleBuffer),
              let jpeg = encode(pixels) else { return }
        // For pictures of the same scene, more fine detail makes a larger JPEG, so the largest is the sharpest.
        if jpeg.count > (best?.jpeg.count ?? 0) { best = Frame(jpeg: jpeg, capturedAt: now) }
        seen += 1
        if seen >= Self.framesToCompare, let best { finish(.success(best)) }
    }

    private func finish(_ result: Result<Frame, Error>) {
        waiting?.resume(with: result)
        waiting = nil
    }

    private func configure() throws {
        guard !configured else { return }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            throw CameraError.unavailable
        }
        let input = try AVCaptureDeviceInput(device: device)
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .hd1280x720
        guard session.canAddInput(input), session.canAddOutput(output) else { throw CameraError.unavailable }
        session.addInput(input)
        session.addOutput(output)
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        if let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        configured = true
    }

    private func encode(_ pixels: CVPixelBuffer) -> Data? {
        let image = CIImage(cvPixelBuffer: pixels)
        let scale = min(1, Self.longestSide / max(image.extent.width, image.extent.height))
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return context.jpegRepresentation(
            of: small,
            colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.6]
        )
    }
}
