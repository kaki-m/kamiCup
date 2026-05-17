import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            DrivingView()
                .tabItem {
                    Label("走行", systemImage: "car.fill")
                }

            HistoryView()
                .tabItem {
                    Label("履歴", systemImage: "clock.fill")
                }
        }
        .tint(.cyan)
        .preferredColorScheme(.dark)
    }
}
