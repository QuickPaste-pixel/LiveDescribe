import CoreMotion
import simd

@MainActor
protocol MotionSource: AnyObject {
    /// Where the camera points now. Nil when the phone has no motion sensors.
    var direction: SIMD3<Double>? { get }
    /// Turns are measured from here.
    func setReference(_ direction: SIMD3<Double>?)
    /// `angle` is asked every time, so a changed setting works at once. Zero means turns are ignored.
    func start(angle: @escaping @MainActor () -> Double, onEvent: @escaping @MainActor (TurnDetector.Event) -> Void)
    func stop()
}

/// The iPhone's motion sensors. They need no permission.
@MainActor
final class Motion: MotionSource {
    private let manager = CMMotionManager()
    private var detector = TurnDetector()
    private(set) var direction: SIMD3<Double>?

    func setReference(_ direction: SIMD3<Double>?) {
        detector.reference = direction
    }

    func start(angle: @escaping @MainActor () -> Double, onEvent: @escaping @MainActor (TurnDetector.Event) -> Void) {
        stop()
        guard manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 0.05
        manager.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { [weak self] motion, _ in
            guard let motion else { return }
            // The back camera looks along the phone's own minus z axis. This is that axis in the room.
            let m = motion.attitude.rotationMatrix
            let direction = -SIMD3(m.m31, m.m32, m.m33)
            let time = motion.timestamp
            MainActor.assumeIsolated {
                guard let self, self.manager.isDeviceMotionActive else { return }
                self.direction = direction
                if let event = self.detector.update(direction, at: time, angle: angle()) { onEvent(event) }
            }
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        detector = TurnDetector()
        direction = nil
    }
}
