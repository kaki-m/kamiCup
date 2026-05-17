import Foundation

struct Score: Codable {
    static let basePoints: Double = 1000

    var spillPenalty: Double = 0
    var spinBonus: Double = 0

    var total: Double {
        max(0, Score.basePoints - spillPenalty + spinBonus)
    }
}

struct SpillEvent: Codable {
    enum Axis: String, Codable { case lateral, longitudinal, combined }
    let timestamp: TimeInterval
    let axis: Axis
    let excessG: Double
    let penalty: Double
}

struct SpinEvent: Codable {
    let startTime: TimeInterval
    let duration: TimeInterval
    let avgAngularVelocity: Double
    let bonus: Double
}
