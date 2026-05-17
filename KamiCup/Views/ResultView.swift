import SwiftUI
import Charts

struct ResultView: View {
    let session: DrivingSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    scoreSummary
                    gCircleChart
                    timelineChart
                }
                .padding()
            }
            .background(Color.black)
            .navigationTitle("走行結果")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                }
            }
        }
    }

    private var scoreSummary: some View {
        VStack(spacing: 12) {
            Text("\(Int(session.scoreTotal))")
                .font(.system(size: 80, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            HStack(spacing: 32) {
                VStack {
                    Text("溢れ")
                        .font(.caption).foregroundStyle(.gray)
                    Text("-\(Int(session.spillPenalty))")
                        .font(.title2.bold()).foregroundStyle(.red)
                }
                VStack {
                    Text("スピン")
                        .font(.caption).foregroundStyle(.gray)
                    Text("+\(Int(session.spinBonus))")
                        .font(.title2.bold()).foregroundStyle(.cyan)
                }
                VStack {
                    Text("時間")
                        .font(.caption).foregroundStyle(.gray)
                    Text(durationText)
                        .font(.title2.bold()).foregroundStyle(.white)
                }
            }
        }
        .padding()
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
    }

    private var gCircleChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Gサークル")
                .font(.headline).foregroundStyle(.white)

            Chart {
                ForEach(Array(session.samples.enumerated()), id: \.offset) { _, s in
                    PointMark(x: .value("横G", s.gx), y: .value("縦G", s.gy))
                        .foregroundStyle(.blue.opacity(0.4))
                        .symbolSize(4)
                }
                // Spill zone circles
                ForEach([-0.5, 0.5], id: \.self) { _ in }
            }
            .chartXScale(domain: -0.6...0.6)
            .chartYScale(domain: -0.6...0.6)
            .chartXAxisLabel("横G")
            .chartYAxisLabel("縦G")
            .frame(height: 260)
            .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var timelineChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Gタイムライン")
                .font(.headline).foregroundStyle(.white)

            Chart {
                ForEach(Array(session.samples.enumerated()), id: \.offset) { _, s in
                    LineMark(
                        x: .value("時間", s.timestamp),
                        y: .value("横G", s.gx)
                    )
                    .foregroundStyle(.orange)
                    LineMark(
                        x: .value("時間", s.timestamp),
                        y: .value("縦G", s.gy)
                    )
                    .foregroundStyle(.green)
                }
            }
            .frame(height: 160)
            .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 12))

            HStack(spacing: 16) {
                Label("横G", systemImage: "circle.fill").foregroundStyle(.orange)
                Label("縦G", systemImage: "circle.fill").foregroundStyle(.green)
            }
            .font(.caption)
        }
    }

    private var durationText: String {
        let m = Int(session.duration) / 60
        let s = Int(session.duration) % 60
        return String(format: "%d:%02d", m, s)
    }

    private func save() {
        modelContext.insert(session)
        try? modelContext.save()
        dismiss()
    }
}
