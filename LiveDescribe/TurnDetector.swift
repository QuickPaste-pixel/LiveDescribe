import simd

/// Decides when the phone has really turned to a new view, and when it is steady again.
/// It only looks at where the camera points, so rolling the phone sideways does not count.
struct TurnDetector {
    enum Event: Equatable { case turned, steady }

    /// Degrees the view may move while the phone still counts as steady.
    private static let steadyAngle = 5.0
    private static let steadyTime = 0.4
    /// Describe the view anyway when the phone never becomes steady, for example while walking.
    private static let longestTurn = 3.0

    /// Where the camera pointed for the description now in use.
    var reference: SIMD3<Double>?
    private var anchor = SIMD3<Double>(0, 0, 0)
    private var anchorTime = 0.0
    private var turnedAt: Double?

    /// `direction` is a unit vector, `time` is in seconds, and `angle` is the smallest turn in degrees.
    mutating func update(_ direction: SIMD3<Double>, at time: Double, angle: Double) -> Event? {
        guard let reference else {
            self.reference = direction
            return nil
        }
        guard let turnedAt else {
            guard angle > 0, Self.degrees(direction, reference) >= angle else { return nil }
            turnedAt = time
            anchor = direction
            anchorTime = time
            return .turned
        }
        if Self.degrees(direction, anchor) > Self.steadyAngle {
            anchor = direction
            anchorTime = time
        }
        guard time - anchorTime >= Self.steadyTime || time - turnedAt >= Self.longestTurn else { return nil }
        self.turnedAt = nil
        self.reference = direction
        return .steady
    }

    static func degrees(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
        acos(min(1, max(-1, simd_dot(a, b)))) * 180 / .pi
    }
}
