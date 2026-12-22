// Where the app gets its pages and live data. Defaults are production; point both at your computer to
// test against a replay (see README "Testing with a replay").
import Foundation

@MainActor
final class AppSettings: ObservableObject {
    static let defaultWeb = "https://www.graveltimes.com/"
    static let defaultFeed = LiveFeed.defaultBase.absoluteString
    /// the Cloudflare Worker: Live Activity push tokens are registered here (POST la/register, la/end)
    static let defaultWorker = "https://graveltimes-live.graveltimes.workers.dev/"

    private let store = UserDefaults.standard

    /// the web app shown in the main view
    @Published var webBase: String { didSet { store.set(webBase, forKey: "webBase") } }
    /// where live/eventN.json and uidsSmall.json come from (a "data/" folder)
    @Published var feedBase: String { didSet { store.set(feedBase, forKey: "feedBase") } }
    /// where push tokens go: the Worker, or `wrangler dev --port 8798` on a computer when testing
    @Published var workerBase: String { didSet { store.set(workerBase, forKey: "workerBase") } }
    /// start Live Activities for followed competitors by push (iOS 17.2+), so every rally day starts on its own
    @Published var autoStart: Bool { didSet { store.set(autoStart, forKey: "autoStart") } }
    /// followed competitor uids, as the web page last reported them (its ☆ follows, through the bridge)
    @Published var followedUids: [Int] { didSet { store.set(followedUids, forKey: "followedUids") } }
    /// ask ActivityKit for a push token per Live Activity, and register it with the Worker for background updates
    @Published var requestPushToken: Bool { didSet { store.set(requestPushToken, forKey: "requestPushToken") } }

    init() {
        webBase = store.string(forKey: "webBase") ?? Self.defaultWeb
        feedBase = store.string(forKey: "feedBase") ?? Self.defaultFeed
        workerBase = store.string(forKey: "workerBase") ?? Self.defaultWorker
        requestPushToken = store.object(forKey: "requestPushToken") as? Bool ?? true
        autoStart = store.object(forKey: "autoStart") as? Bool ?? true
        followedUids = store.array(forKey: "followedUids") as? [Int] ?? []
    }

    var webURL: URL { Self.folderURL(webBase) ?? URL(string: Self.defaultWeb)! }
    var feedURL: URL { Self.folderURL(feedBase) ?? LiveFeed.defaultBase }
    var workerURL: URL { Self.folderURL(workerBase) ?? URL(string: Self.defaultWorker)! }
    var isProduction: Bool { webBase == Self.defaultWeb && feedBase == Self.defaultFeed && workerBase == Self.defaultWorker }

    func resetToProduction() {
        webBase = Self.defaultWeb
        feedBase = Self.defaultFeed
        workerBase = Self.defaultWorker
    }

    /// all pointed at one computer: the web app from `node server.js --live …` (port 8787 unless PORT is
    /// set), live files from the replay server (port 8799) and the Worker from `wrangler dev` (port 8798,
    /// with LIVE_UPSTREAM pointed at the replay so it pushes for the same rally)
    func useComputer(host: String, webPort: Int = 8787, replayPort: Int = 8799, workerPort: Int = 8798) {
        let h = host.trimmingCharacters(in: .whitespaces)
        webBase = "http://\(h):\(webPort)/"
        feedBase = "http://\(h):\(replayPort)/data/"
        workerBase = "http://\(h):\(workerPort)/"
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
