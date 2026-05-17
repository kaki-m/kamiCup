import SwiftUI

struct DrivingView: View {
    @StateObject private var motion = MotionManager()
    @StateObject private var scorer = ScoreCalculator()
    @State private var isRunning = false
    @State private var waterLevel: Double = 1.0
    @State private var cupResetSignal = 0
    @State private var finishedSession: DrivingSession?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                scoreHeader
                Spacer()
                cupView
                Spacer()
                statusRow
                controlBar
            }
        }
        .sheet(item: $finishedSession) { session in
            ResultView(session: session)
        }
    }

    private var scoreHeader: some View {
        VStack(spacing: 4) {
            Text("\(Int(scorer.score.total))")
                .font(.system(size: 72, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .contentTransition(.numericText())
            HStack(spacing: 24) {
                Label("-\(Int(scorer.score.spillPenalty))", systemImage: "drop.fill")
                    .foregroundStyle(Color(red: 0.2, green: 0.6, blue: 1.0))
                Label("+\(Int(scorer.score.spinBonus))", systemImage: "hurricane")
                    .foregroundStyle(.green)
            }
            .font(.system(size: 18, weight: .semibold))
        }
        .padding(.top, 20)
    }

    private var cupView: some View {
        ZStack {
            WaterCupSceneView(
                gx: motion.currentSample.gx,
                gy: motion.currentSample.gy,
                gz: motion.currentSample.gz,
                isSpinning: scorer.isSpinning,
                resetSignal: cupResetSignal,
                onWaterLevelChanged: { level in
                    waterLevel = level
                },
                onSpill: { fraction in
                    if isRunning {
                        scorer.recordPhysicsSpill(fraction: fraction)
                    }
                }
            )
            .frame(width: 360, height: 360)

            if scorer.isSpinning {
                VStack(spacing: 4) {
                    Text("SPIN!")
                        .font(.system(size: 26, weight: .heavy))
                        .foregroundStyle(.green)
                        .shadow(color: .green, radius: 10)
                    if scorer.spinCombo >= 2 {
                        Text("COMBO x\(scorer.spinCombo)")
                            .font(.system(size: 18, weight: .heavy))
                            .foregroundStyle(.yellow)
                            .shadow(color: .yellow, radius: 6)
                    }
                }
                .offset(y: 158)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: scorer.isSpinning)
    }

    private var statusRow: some View {
        HStack(spacing: 16) {
            GaugeView(label: "水量", value: waterLevel, color: .blue)
            GaugeView(label: "横G", value: min(1, abs(motion.currentSample.gx) / 0.5), color: .orange)
            GaugeView(label: "縦G", value: min(1, abs(motion.currentSample.gy) / 0.4), color: .green)
            GaugeView(label: "垂直G", value: min(1, abs(motion.currentSample.gz) / 0.5), color: .purple)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
    }

    private var controlBar: some View {
        Button(isRunning ? "停止" : "開始") {
            isRunning ? stop() : start()
        }
        .buttonStyle(.borderedProminent)
        .tint(isRunning ? .red : .green)
        .font(.title3.bold())
        .frame(minWidth: 160)
        .padding(.bottom, 32)
    }

    private func start() {
        scorer.reset()
        waterLevel = 1.0
        cupResetSignal += 1
        isRunning = true
        motion.startUpdates { sample in
            scorer.process(sample: sample)
        }
    }

    private func stop() {
        isRunning = false
        let samples = motion.stopUpdates()
        let start = motion.startTime ?? Date()
        let duration = Date().timeIntervalSince(start)

        let session = DrivingSession(
            startTime: start,
            duration: duration,
            samples: samples,
            spillEvents: scorer.spillEvents,
            spinEvents: scorer.spinEvents,
            score: scorer.score
        )
        finishedSession = session
    }
}

struct GaugeView: View {
    let label: String
    let value: Double
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.gray)
            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white.opacity(0.1))
                    RoundedRectangle(cornerRadius: 4)
                        .fill(color)
                        .frame(height: geo.size.height * value)
                }
            }
            .frame(width: 32, height: 80)
        }
    }
}
