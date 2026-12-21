// Where the app gets its pages and live data. Defaults are production; point both at your computer to
// test against a replay (see README "Testing with a replay").
import Foundation

@MainActor
final class AppSettings: ObservableObject {
    static let defaultWeb = "https://www.graveltimes.com/"
    static let defaultFeed = LiveFeed.defaultBase.absoluteString

    private let store = UserDefaults.standard

    /// the web app shown in the main view
    @Published var webBase: String { didSet { store.set(webBase, forKey: "webBase") } }
    /// where live/eventN.json and uidsSmall.json come from (a "data/" folder)
    @Published var feedBase: String { didSet { store.set(feedBase, forKey: "feedBase") } }
    /// ask ActivityKit for a push token per Live Activity (shown in the app, for APNs tests)
    @Published var requestPushToken: Bool { didSet { store.set(requestPushToken, forKey: "requestPushToken") } }

    init() {
        webBase = store.string(forKey: "webBase") ?? Self.defaultWeb
        feedBase = store.string(forKey: "feedBase") ?? Self.defaultFeed
        requestPushToken = store.object(forKey: "requestPushToken") as? Bool ?? true
    }

    var webURL: URL { Self.folderURL(webBase) ?? URL(string: Self.defaultWeb)! }
    var feedURL: URL { Self.folderURL(feedBase) ?? LiveFeed.defaultBase }
    var isProduction: Bool { webBase == Self.defaultWeb && feedBase == Self.defaultFeed }

    func resetToProduction() {
        webBase = Self.defaultWeb
        feedBase = Self.defaultFeed
    }

    /// both pointed at one computer: the web app from `node server.js --live …` (port 8787 unless PORT is
    /// set) and live files from the replay server (port 8799)
    func useComputer(host: String, webPort: Int = 8787, replayPort: Int = 8799) {
        let h = host.trimmingCharacters(in: .whitespaces)
        webBase = "http://\(h):\(webPort)/"
        feedBase = "http://\(h):\(replayPort)/data/"
    }

    /// graveltimes://r/live-1/team/24  ->  <web>/#/r/live-1/team/24
    func webURL(forDeepLink url: URL) -> URL? {
        guard url.scheme == "graveltimes" else { return nil }
        let route = "/" + (url.host ?? "") + url.path
        var c = URLComponents(url: webURL, resolvingAgainstBaseURL: false)
        c?.fragment = route == "/" ? nil : route
        return c?.url
    }

    private static func folderURL(_ s: String) -> URL? {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard let u = URL(string: t.hasSuffix("/") ? t : t + "/"), u.scheme == "http" || u.scheme == "https", u.host != nil else { return nil }
        return u
    }
}
