import Foundation

@MainActor
final class ScoreCalculator: ObservableObject {
    @Published var score = Score()
    @Published var isSpinning = false
    @Published var spinCombo: Int = 0  // 0 = none, 1 = first, 2+ = combo

    // --- Spin detection ---
    private var cumulativeRotation: Double = 0  // radians in current direction
    private var lastRotationSign:   Double = 0  // +1 CCW / -1 CW / 0 undefined

    // --- Combo ---
    private var currentCombo:       Int    = 0
    private var lastSpinTimestamp:  TimeInterval = 0
    private let comboTimeout:       TimeInterval = 4.0  // s before combo resets

    // --- Timing ---
    private var spinDisplayEnd:    TimeInterval = 0
    private(set) var lastTimestamp: TimeInterval = 0
    private var previousAngle:     Double?
    private var previousTimestamp: TimeInterval?

    // --- Constants ---
    private let rotationThreshold:  Double = .pi       // 180° per bonus event
    private let minMagnitude:       Double = 0.08
    private let maxMagnitude:       Double = 0.70
    private let baseBonusPerSpin:   Double = 10.0
    private let maxComboMultiplier: Int    = 6
    private let spinDisplayDuration: TimeInterval = 1.5

    // --- History ---
    private(set) var spillEvents: [SpillEvent] = []
    private(set) var spinEvents:  [SpinEvent]  = []

    // MARK: - Public API

    func reset() {
        score = Score()
        isSpinning = false
        spinCombo = 0
        spillEvents = []
        spinEvents  = []
        cumulativeRotation = 0
        lastRotationSign   = 0
        currentCombo       = 0
        lastSpinTimestamp  = 0
        spinDisplayEnd     = 0
        previousAngle      = nil
        previousTimestamp  = nil
        lastTimestamp      = 0
    }

    /// Called by physics simulation each time water spills.
    /// Spilling cancels the in-progress spin and resets the combo.
    func recordPhysicsSpill(fraction: Double) {
        let penalty = fraction * 1000.0
        score.spillPenalty += penalty
        spillEvents.append(SpillEvent(
            timestamp: lastTimestamp,
            axis: .combined,
            excessG: fraction,
            penalty: penalty
        ))

        // Spill wipes out spin progress and the combo streak
        cumulativeRotation = 0
        lastRotationSign   = 0
        currentCombo       = 0
        spinCombo          = 0
    }

    /// Called at 100 Hz from the sensor — runs spin detection.
    func process(sample: GSample) {
        lastTimestamp = sample.timestamp
        evaluateSpin(sample: sample)
        isSpinning = sample.timestamp < spinDisplayEnd
        previousTimestamp = sample.timestamp
        previousAngle = sample.angle
    }

    // MARK: - Spin detection

    private func evaluateSpin(sample: GSample) {
        let mag = sample.magnitude
        guard let prevAngle = previousAngle else { return }

        // Outside meaningful G range — bleed off accumulation slowly
        guard mag >= minMagnitude && mag <= maxMagnitude else {
            cumulativeRotation = max(0, cumulativeRotation - 0.05)
            if cumulativeRotation == 0 { lastRotationSign = 0 }
            return
        }

        // Signed angle change of the G-vector (−π…+π)
        var delta = sample.angle - prevAngle
        if delta >  .pi { delta -= 2 * .pi }
        if delta < -.pi { delta += 2 * .pi }
        guard abs(delta) > 0.002 else { return }

        let sign = delta > 0 ? 1.0 : -1.0

        if lastRotationSign == 0 {
            lastRotationSign   = sign
            cumulativeRotation = abs(delta)
        } else if sign == lastRotationSign {
            cumulativeRotation += abs(delta)
        } else {
            // Direction reversed — penalise 3× the reversal angle
            cumulativeRotation = max(0, cumulativeRotation - abs(delta) * 3)
            if cumulativeRotation < 0.01 { lastRotationSign = sign }
        }

        // Award bonus when 180° of consistent rotation is accumulated
        if cumulativeRotation >= rotationThreshold {
            cumulativeRotation -= rotationThreshold

            // Combo: reset if too much time since last spin
            if sample.timestamp - lastSpinTimestamp > comboTimeout {
                currentCombo = 0
            }
            currentCombo += 1
            lastSpinTimestamp = sample.timestamp
            spinCombo = currentCombo

            // Points scale with combo (capped at maxComboMultiplier)
            let multiplier = Double(min(currentCombo, maxComboMultiplier))
            let bonus = baseBonusPerSpin * multiplier
            score.spinBonus += bonus

            spinDisplayEnd = sample.timestamp + spinDisplayDuration

            let dt = previousTimestamp.map { sample.timestamp - $0 } ?? 0.01
            spinEvents.append(SpinEvent(
                startTime: sample.timestamp,
                duration: spinDisplayDuration,
                avgAngularVelocity: delta / max(dt, 0.001),
                bonus: bonus
            ))
        }
    }
}
