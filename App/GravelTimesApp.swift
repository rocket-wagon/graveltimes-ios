import SwiftUI

@main
struct GravelTimesApp: App {
    /// notifications: the APNs token and taps (PushNotifications.swift)
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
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
                // notifications may have been switched on/off in Settings meanwhile
                Task { await PushNotifications.shared.refreshPermission() }
                activities.startPolling()
                Task { await activities.pollOnce() }
            } else if phase == .background {
                activities.stopPolling()
            }
        }
    }
}
