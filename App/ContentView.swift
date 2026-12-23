import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var activities: LiveActivityManager
    @State private var load: URL?
    @State private var currentURL: URL?
    @State private var showSheet = false
    #if DEBUG
    /// one per gallery link (a fresh id each time, so a new link always opens a new gallery with its settings)
    struct GalleryRequest: Identifiable { let id = UUID(); let variant: GalleryVariant; let only: String? }
    @State private var gallery: GalleryRequest?
    #endif

    var body: some View {
        WebView(initialURL: settings.webURL, load: $load,
                onURLChange: { currentURL = $0 },
                onMessage: handle)
            .ignoresSafeArea(edges: .bottom)
            .overlay(alignment: .bottomTrailing) {
                Button { showSheet = true } label: {
                    Image(systemName: activities.activities.isEmpty ? "bolt.badge.clock" : "bolt.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(Circle().fill(Color.accentColor))
                        .shadow(radius: 3, y: 1)
                }
                .accessibilityLabel("Live Activities")
                .padding(.trailing, 16)
                .padding(.bottom, 24)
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
        case "openLiveActivities":
            showSheet = true
        case "follows":
            // the page's followed competitors (on load and on every change): auto-started Live Activities
            let uids = (msg["uids"] as? [Any] ?? []).compactMap { ($0 as? Int) ?? ($0 as? NSNumber)?.intValue }
            activities.setFollows(uids)
        default:
            break
        }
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
