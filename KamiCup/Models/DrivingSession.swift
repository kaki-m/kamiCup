import Foundation
import SwiftData

@Model
final class DrivingSession {
    var id: UUID
    var startTime: Date
    var duration: TimeInterval
    var samplesData: Data
    var spillEventsData: Data
    var spinEventsData: Data
    var scoreTotal: Double
    var spillPenalty: Double
    var spinBonus: Double

    init(
        startTime: Date,
        duration: TimeInterval,
        samples: [GSample],
        spillEvents: [SpillEvent],
        spinEvents: [SpinEvent],
        score: Score
    ) {
        self.id = UUID()
        self.startTime = startTime
        self.duration = duration
        let encoder = JSONEncoder()
        self.samplesData = (try? encoder.encode(samples)) ?? Data()
        self.spillEventsData = (try? encoder.encode(spillEvents)) ?? Data()
        self.spinEventsData = (try? encoder.encode(spinEvents)) ?? Data()
        self.scoreTotal = score.total
        self.spillPenalty = score.spillPenalty
        self.spinBonus = score.spinBonus
    }

    var samples: [GSample] {
        (try? JSONDecoder().decode([GSample].self, from: samplesData)) ?? []
    }

    var spillEvents: [SpillEvent] {
        (try? JSONDecoder().decode([SpillEvent].self, from: spillEventsData)) ?? []
    }

    var spinEvents: [SpinEvent] {
        (try? JSONDecoder().decode([SpinEvent].self, from: spinEventsData)) ?? []
    }
}
