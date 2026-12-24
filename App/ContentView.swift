import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var activities: LiveActivityManager
    @State private var load: URL?
    @State private var currentURL: URL?
    @State private var showSheet = false
    @State private var js: String?
    @ObservedObject private var push = PushNotifications.shared
    /// the launch splash (SplashView), until the page has drawn its first screen ({action: 'ready'})
    @State private var splash = true
    /// the longest it stays up: covers a first load on slow 4G (measured 5.3 s, Dec 2026); slower than that,
    /// the page's own "Loading…" takes over
    static let splashLimit: Duration = .seconds(5)
    #if DEBUG
    /// one per gallery link (a fresh id each time, so a new link always opens a new gallery with its settings)
    struct GalleryRequest: Identifiable { let id = UUID(); let variant: GalleryVariant; let only: String? }
    @State private var gallery: GalleryRequest?
    #endif

    var body: some View {
        // no floating button any more: the Live Activities sheet opens from the page (Settings → Alerts & Lock
        // Screen → Live Activities on this iPhone, bridge action openLiveActivities)
        WebView(initialURL: settings.webURL, pageWorker: settings.pageWorker, load: $load, js: $js,
                onURLChange: { currentURL = $0 },
                onMessage: handle)
            // a new page address or test Worker (debug config link) rebuilds the web view, so its startup
            // scripts (GravelTimesNative, localStorage.workerApi) are made again with the new values
            .id("\(settings.webBase)|\(settings.pageWorker ?? "")")
            .ignoresSafeArea(edges: .bottom)
            .overlay {
                if splash { SplashView().transition(.opacity) }
            }
            .task {
                try? await Task.sleep(for: Self.splashLimit)
                endSplash()
            }
            .sheet(isPresented: $showSheet) {
                LiveActivitySheet(prefill: Prefill(url: currentURL), reloadWeb: { load = settings.webURL })
            }
            #if DEBUG
            .fullScreenCover(item: $gallery) { g in
                DesignGallery(variant: g.variant, only: g.only).overlay(alignment: .topTrailing) {
                    if g.only == nil { Button("Done") { gallery = nil }.padding(.trailing).padding(.top, 2).tint(.white) }
                }
            }
            #endif
            // a tapped notification: open its route ("/#/r/live-1/stage/3?hl=978") in the web app
            .onReceive(push.$openPath.compactMap { $0 }) { path in
                if let target = URL(string: path, relativeTo: settings.webURL) { load = target.absoluteURL }
                push.openPath = nil
            }
            // notifications switched on/off in iOS Settings: let the page know without a reload
            .onChange(of: push.permission) { _, p in
                js = "window.GravelTimesNative && (window.GravelTimesNative.pushPermission = '\(p)')"
            }
            .onOpenURL { url in
                #if DEBUG
                // graveltimes://config?worker=<url>&feed=<url>&web=<url>: point the app at a test setup (e.g. the
                // staging Worker and a replay through a tunnel), opened from the Mac with
                // `xcrun devicectl device process launch --device <id> --payload-url '<link>' com.graveltimes.app`.
                // graveltimes://config?reset=1 goes back to production.
                if url.host == "config" {
                    let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                    let val = { (k: String) in q.first { $0.name == k }?.value }
                    if val("reset") != nil { settings.resetToProduction() }
                    if let w = val("worker") { settings.workerBase = w }
                    if let w = val("pageWorker") { settings.pageWorker = w.isEmpty ? nil : w }
                    if let f = val("feed") { settings.feedBase = f }
                    if let w = val("web") { settings.webBase = w; load = settings.webURL }
                    activities.feedChanged()
                    Task { await activities.registerStartToken() }
                    showSheet = true // shows the addresses now in use (Data source)
                    return
                }
                // graveltimes://gallery?v=B: the Live Activity design gallery (DesignGallery.swift)
                if url.host == "gallery" {
                    let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                    let v = q.first { $0.name == "v" }?.value
                    // ?only=lock|island|watch: just those parts, to fit one screenshot (captured states)
                    gallery = GalleryRequest(variant: v.flatMap(GalleryVariant.init(rawValue:)) ?? .A, only: q.first { $0.name == "only" }?.value)
                    return
                }
                #endif
                // graveltimes://follow?slot=1&car=24 starts a Live Activity (tests, links from the web app)
                if url.host == "follow", let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
                   let slot = q.first(where: { $0.name == "slot" })?.value.flatMap(Int.init), (1...4).contains(slot),
                   let car = q.first(where: { $0.name == "car" })?.value, !car.isEmpty {
                    Task { await activities.start(slot: slot, car: car) }
                } else if let target = settings.webURL(forDeepLink: url) {
                    load = target
                }
            }
    }

    /// messages from the web page (see WebView.swift)
    private func handle(_ msg: [String: Any]) {
        switch msg["action"] as? String {
        case "startLiveActivity":
            let slot = (msg["slot"] as? Int) ?? Int(msg["slot"] as? String ?? "") ?? 0
            let car = (msg["car"] as? String) ?? (msg["car"] as? Int).map(String.init) ?? ""
            guard (1...4).contains(slot), !car.isEmpty else { return }
            Task { await activities.start(slot: slot, car: car) }
        case "endLiveActivities":
            Task { await activities.endAll() }
        case "ready":
            endSplash()
        case "openLiveActivities":
            showSheet = true
        case "follows":
            // the page's Lock Screen picks (on load and on every change): who gets an automatic Live Activity
            let ints = { (v: Any?) in (v as? [Any] ?? []).compactMap { ($0 as? Int) ?? ($0 as? NSNumber)?.intValue } }
            activities.setLockScreen(ints(msg["lockScreen"]))
        case "requestPush":
            // the page's first Alerts tap: permission + APNs token, answered through window.__gtPush
            Task {
                let r = await push.request()
                js = "window.__gtPush && window.__gtPush(\(push.answer(token: r.token, permission: r.permission)))"
            }
        default:
            break
        }
    }

    private func endSplash() {
        guard splash else { return }
        withAnimation(.easeOut(duration: 0.35)) { splash = false }
    }
}

/// a car to suggest, read from the page being shown: #/r/live-<slot>/team/<car>
struct Prefill {
    var slot: Int?
    var car: String?

    init(url: URL?) {
        guard let frag = url?.fragment, let route = frag.split(separator: "?").first else { return }
        let parts = route.split(separator: "/").map(String.init)
        // ["r", "live-1", "team", "24"]
        guard parts.count >= 2, parts[0] == "r", parts[1].hasPrefix("live-"), let n = Int(parts[1].dropFirst(5)) else { return }
        slot = n
        if parts.count >= 4, parts[2] == "team" { car = parts[3].removingPercentEncoding }
    }
}
