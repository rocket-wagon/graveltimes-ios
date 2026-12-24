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
    /// the (up to 2) followed competitors whose Live Activity starts by itself on rally day: the web page's
    /// "Lock Screen" picks on its Following card, reported through the bridge (action 'follows', lockScreen)
    @Published var lockScreenUids: [Int] { didSet { store.set(lockScreenUids, forKey: "lockScreenUids") } }
    /// testing only (debug config link pageWorker=): the Worker the web page itself calls (its
    /// localStorage.workerApi), e.g. the staging Worker; nil = the page's own choice (production)
    @Published var pageWorker: String? { didSet { store.set(pageWorker, forKey: "pageWorker") } }
    /// ask ActivityKit for a push token per Live Activity, and register it with the Worker for background updates
    @Published var requestPushToken: Bool { didSet { store.set(requestPushToken, forKey: "requestPushToken") } }

    init() {
        webBase = store.string(forKey: "webBase") ?? Self.defaultWeb
        feedBase = store.string(forKey: "feedBase") ?? Self.defaultFeed
        workerBase = store.string(forKey: "workerBase") ?? Self.defaultWorker
        requestPushToken = store.object(forKey: "requestPushToken") as? Bool ?? true
        lockScreenUids = store.array(forKey: "lockScreenUids") as? [Int] ?? []
        pageWorker = store.string(forKey: "pageWorker")
    }

    var webURL: URL { Self.folderURL(webBase) ?? URL(string: Self.defaultWeb)! }
    var feedURL: URL { Self.folderURL(feedBase) ?? LiveFeed.defaultBase }
    var workerURL: URL { Self.folderURL(workerBase) ?? URL(string: Self.defaultWorker)! }
    var isProduction: Bool { webBase == Self.defaultWeb && feedBase == Self.defaultFeed && workerBase == Self.defaultWorker }

    func resetToProduction() {
        webBase = Self.defaultWeb
        feedBase = Self.defaultFeed
        workerBase = Self.defaultWorker
        pageWorker = nil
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
