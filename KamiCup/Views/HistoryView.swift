import SwiftUI
import SwiftData
import Charts

struct HistoryView: View {
    @Query(sort: \DrivingSession.startTime, order: .reverse)
    private var sessions: [DrivingSession]

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if sessions.isEmpty {
                    ContentUnavailableView(
                        "走行履歴なし",
                        systemImage: "car.fill",
                        description: Text("走行を開始してスコアを記録しましょう")
                    )
                    .foregroundStyle(.white)
                } else {
                    List {
                        scoreChart
                        ForEach(sessions) { session in
                            SessionRow(session: session)
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("履歴")
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
    }

    private var scoreChart: some View {
        Section {
            Chart(sessions.reversed().suffix(20)) { session in
                LineMark(
                    x: .value("日時", session.startTime),
                    y: .value("スコア", session.scoreTotal)
                )
                .foregroundStyle(.cyan)
                PointMark(
                    x: .value("日時", session.startTime),
                    y: .value("スコア", session.scoreTotal)
                )
                .foregroundStyle(.cyan)
            }
            .chartYScale(domain: 0...1200)
            .frame(height: 160)
            .listRowBackground(Color.white.opacity(0.05))
        } header: {
            Text("スコア推移").foregroundStyle(.gray)
        }
    }
}

struct SessionRow: View {
    let session: DrivingSession

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(session.startTime.formatted(date: .abbreviated, time: .shortened))
                    .foregroundStyle(.white)
                HStack(spacing: 12) {
                    Label("-\(Int(session.spillPenalty))", systemImage: "drop.fill")
                        .foregroundStyle(.red)
                    Label("+\(Int(session.spinBonus))", systemImage: "hurricane")
                        .foregroundStyle(.cyan)
                }
                .font(.caption)
            }
            Spacer()
            Text("\(Int(session.scoreTotal))")
                .font(.title2.bold())
                .foregroundStyle(.white)
        }
        .listRowBackground(Color.white.opacity(0.05))
    }
}
