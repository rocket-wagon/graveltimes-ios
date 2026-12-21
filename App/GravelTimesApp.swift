import SwiftUI

@main
struct GravelTimesApp: App {
    @StateObject private var settings: AppSettings
    @StateObject private var activities: LiveActivityManager
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let s = AppSettings()
        _settings = StateObject(wrappedValue: s)
        _activities = StateObject(wrappedValue: LiveActivityManager(settings: s))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
                .environmentObject(activities)
        }
        .onChange(of: scenePhase) { _, phase in
            // live updates come from this app while it's open (see LiveActivityManager)
            if phase == .active {
                activities.startPolling()
                Task { await activities.pollOnce() }
            } else if phase == .background {
                activities.stopPolling()
            }
        }
    }
}
