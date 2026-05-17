import CoreMotion
import Combine

@MainActor
final class MotionManager: ObservableObject {
    @Published var currentSample: GSample = GSample(timestamp: 0, gx: 0, gy: 0, gz: 0)

    private let motion = CMMotionManager()
    private let queue = OperationQueue()
    private let updateInterval: TimeInterval = 1.0 / 100.0
    private let alpha: Double = 0.15

    private var filteredGx: Double = 0
    private var filteredGy: Double = 0
    private var filteredGz: Double = 0

    // Warm-up: discard initial noisy samples before session timing starts
    private var warmupCount = 0
    private let warmupTarget = 20  // ~0.2s at 100 Hz

    private(set) var startTime: Date?
    private var sampleBuffer: [GSample] = []

    func startUpdates(onSample: @escaping @Sendable (GSample) -> Void) {
        guard motion.isDeviceMotionAvailable else { return }
        motion.deviceMotionUpdateInterval = updateInterval
        startTime = nil
        sampleBuffer = []
        warmupCount = 0
        filteredGx = 0; filteredGy = 0; filteredGz = 0

        motion.startDeviceMotionUpdates(to: queue) { [weak self] data, _ in
            guard let self, let data else { return }
            Task { @MainActor in
                self.process(data: data, onSample: onSample)
            }
        }
    }

    func stopUpdates() -> [GSample] {
        motion.stopDeviceMotionUpdates()
        return sampleBuffer
    }

    private func process(data: CMDeviceMotion, onSample: (GSample) -> Void) {
        let ax = data.userAcceleration.x
        let ay = data.userAcceleration.y
        let az = data.userAcceleration.z
        let gv = data.gravity  // normalized DOWN vector in device frame

        // Vertical G: projection onto upward direction.
        // Positive = upward acceleration (bump); negative = reduced gravity (airborne).
        let vertProj = ax * gv.x + ay * gv.y + az * gv.z  // a · g_down
        let rawVertG = -vertProj

        // Horizontal G: subtract the vertical component from each device-frame axis.
        // h = a - (a·g_down)*g_down ensures bumps don't contaminate lateral/longitudinal
        // regardless of how the phone is tilted or mounted.
        let hax = ax - vertProj * gv.x
        let hay = ay - vertProj * gv.y

        filteredGx = alpha * hax      + (1 - alpha) * filteredGx
        filteredGy = alpha * hay      + (1 - alpha) * filteredGy
        filteredGz = alpha * rawVertG + (1 - alpha) * filteredGz

        warmupCount += 1
        if warmupCount == warmupTarget { startTime = Date() }
        guard warmupCount >= warmupTarget else { return }

        let elapsed = startTime.map { Date().timeIntervalSince($0) } ?? 0
        let sample = GSample(timestamp: elapsed, gx: filteredGx, gy: filteredGy, gz: filteredGz)
        currentSample = sample
        sampleBuffer.append(sample)
        onSample(sample)
    }
}
