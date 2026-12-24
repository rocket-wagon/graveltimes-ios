// Ordinary notifications (not Live Activities): a followed competitor's stage times, penalties and
// retirements, sent by the Cloudflare Worker as APNs alerts -- the native counterpart of the web app's web push.
//
// The web page drives it (stage-times public/js/push.js): on a first "Alerts" tap it posts {action:
// 'requestPush'}; this asks iOS for permission, registers for remote notifications, and hands the device token
// back to the page (window.__gtPush), which registers it with the Worker as a push device
// (apns:<env>:<token>) along with the follows and muted competitors. The page reads the current permission
// and token from window.GravelTimesNative on every load (WebView.swift), so a rotated token gets re-registered.
// Tapping a notification opens its `url` (a web app route) in the app.
import SwiftUI
import UIKit
import UserNotifications

enum APNsEnvironment {
    /// APNs sandbox for Xcode (Debug) builds, production for TestFlight / App Store (Release)
    static let current: String = {
        #if DEBUG
        return "development"
        #else
        return "production"
        #endif
    }()
}

@MainActor
final class PushNotifications: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = PushNotifications()

    /// "granted" | "denied" | "default" (not asked yet), as the web page expects
    @Published private(set) var permission = "default"
    /// the APNs device token (hex), once iOS has given one
    @Published private(set) var token: String? = UserDefaults.standard.string(forKey: "apnsToken")
    /// a tapped notification's route, for ContentView to open
    @Published var openPath: String?

    private var waiting: [CheckedContinuation<String?, Never>] = []

    func refreshPermission() async {
        let s = await UNUserNotificationCenter.current().notificationSettings()
        switch s.authorizationStatus {
        case .authorized, .provisional, .ephemeral: permission = "granted"
        case .denied: permission = "denied"
        default: permission = "default"
        }
    }

    /// on launch: if notifications are allowed, ask iOS for the (possibly rotated) token again
    func launch() async {
        await refreshPermission()
        if permission == "granted" { UIApplication.shared.registerForRemoteNotifications() }
    }

    /// from a tap in the page: ask for permission if needed, then the device token
    func request() async -> (token: String?, permission: String) {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        await refreshPermission()
        guard granted else { return (nil, permission) }
        let t: String? = await withCheckedContinuation { (c: CheckedContinuation<String?, Never>) in
            waiting.append(c)
            UIApplication.shared.registerForRemoteNotifications()
        }
        return (t, permission)
    }

    // AppDelegate hands these over
    func didRegister(_ data: Data) {
        let hex = data.map { String(format: "%02x", $0) }.joined()
        token = hex
        UserDefaults.standard.set(hex, forKey: "apnsToken")
        resume(hex)
    }

    func didFail(_ error: Error) {
        print("Remote notification registration failed: \(error.localizedDescription)")
        resume(nil)
    }

    private func resume(_ t: String?) {
        let w = waiting
        waiting = []
        w.forEach { $0.resume(returning: t) }
    }

    /// what the page reads at document start (window.GravelTimesNative's push fields), as JSON
    var pageState: String {
        var o: [String: Any] = ["push": true, "pushPermission": permission]
        if let token { o["pushToken"] = ["token": token, "env": APNsEnvironment.current] }
        let data = (try? JSONSerialization.data(withJSONObject: o)) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    /// the answer to the page's requestPush, as JSON
    func answer(token: String?, permission: String) -> String {
        var o: [String: Any] = ["permission": permission]
        if let token { o["token"] = token; o["env"] = APNsEnvironment.current }
        let data = (try? JSONSerialization.data(withJSONObject: o)) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// in the foreground too: show it (the page may be somewhere else entirely)
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    /// tapped: open the route it carries (e.g. "/#/r/live-1/stage/3?hl=978")
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let path = response.notification.request.content.userInfo["url"] as? String
        await MainActor.run { if let path { self.openPath = path } }
    }
}

@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = PushNotifications.shared
        Task { await PushNotifications.shared.launch() }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in PushNotifications.shared.didRegister(deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Task { @MainActor in PushNotifications.shared.didFail(error) }
    }
}
