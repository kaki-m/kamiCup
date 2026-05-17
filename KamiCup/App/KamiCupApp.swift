import SwiftUI
import SwiftData

@main
struct KamiCupApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: DrivingSession.self)
    }
}
