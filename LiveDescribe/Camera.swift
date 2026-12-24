import AVFoundation
import CoreImage
import ImageIO
import QuartzCore

/// One picture, with the moment it was taken on the `CACurrentMediaTime` clock.
struct Frame {
    let jpeg: Data
    let capturedAt: TimeInterval
    /// Brightness of the picture in 16 by 16 squares, to notice when nothing has changed.
    var brightness: [Int] = []

    func looksLike(_ other: Frame) -> Bool {
        guard !brightness.isEmpty, brightness.count == other.brightness.count else { return false }
        let differences = zip(brightness, other.brightness).map { abs($0 - $1) }
        return differences.max()! <= 20 && differences.reduce(0, +) <= 4 * differences.count
    }
}

protocol FrameSource: AnyObject {
    func start() async throws
    func stop()
    /// A detailed picture is larger, for reading text and answering questions.
    func capture(detailed: Bool) async throws -> Frame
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

    private let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "camera")
    private let context = CIContext()
    private var configured = false
    private var readyAt: TimeInterval = 0
    private var waiting: CheckedContinuation<Frame, Error>?
    private var request = 0
    private var detailed = false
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
    func capture(detailed: Bool) async throws -> Frame {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                self.finish(.failure(CancellationError()))
                self.request += 1
                self.detailed = detailed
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
        if jpeg.count > (best?.jpeg.count ?? 0) { best = Frame(jpeg: jpeg, capturedAt: now, brightness: Self.brightness(pixels)) }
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
        session.sessionPreset = .hd1920x1080
        guard session.canAddInput(input), session.canAddOutput(output) else { throw CameraError.unavailable }
        session.addInput(input)
        session.addOutput(output)
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        output.setSampleBufferDelegate(self, queue: queue)
        if let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        configured = true
    }

    private static func brightness(_ pixels: CVPixelBuffer) -> [Int] {
        // The first plane of the camera's normal format holds one byte of brightness per pixel.
        guard CVPixelBufferIsPlanar(pixels) else { return [] }
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(pixels, 0) else { return [] }
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        let row = CVPixelBufferGetBytesPerRowOfPlane(pixels, 0)
        let width = CVPixelBufferGetWidthOfPlane(pixels, 0) / 16
        let height = CVPixelBufferGetHeightOfPlane(pixels, 0) / 16
        return (0..<256).map { square in
            var sum = 0, count = 0
            for y in stride(from: square / 16 * height, to: (square / 16 + 1) * height, by: 4) {
                for x in stride(from: square % 16 * width, to: (square % 16 + 1) * width, by: 4) {
                    sum += Int(bytes[y * row + x])
                    count += 1
                }
            }
            return count == 0 ? 0 : sum / count
        }
    }

    private func encode(_ pixels: CVPixelBuffer) -> Data? {
        let image = CIImage(cvPixelBuffer: pixels)
        let scale = min(1, (detailed ? 1920 : 1024) / max(image.extent.width, image.extent.height))
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return context.jpegRepresentation(
            of: small,
            colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): detailed ? 0.8 : 0.6]
        )
    }
}
