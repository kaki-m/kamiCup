import Foundation

struct GSample: Codable {
    let timestamp: TimeInterval
    let gx: Double
    let gy: Double
    let gz: Double

    var magnitude: Double {
        sqrt(gx * gx + gy * gy)
    }

    var angle: Double {
        atan2(gx, gy)
    }
}
