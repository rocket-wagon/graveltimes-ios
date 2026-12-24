// Starts, updates and ends the Live Activities (one per followed car).
//
// Updates, phase 1 (this file): the app polls the car's live file every 15 s while it's running and
// updates the activity itself. iOS suspends the app soon after it leaves the screen, so with the app
// closed the Lock Screen shows the last state with its "updated … ago" line.
// Phase 2: each activity's push token is registered with the Cloudflare Worker (POST la/register), which
// already polls the live files; it works out the same state (the shared activity-core.js) and sends APNs
// Live Activity pushes, so the activity updates with the app closed, and ends it when the rally leaves its
// slot. Ending an activity here unregisters it (la/end). Needs the push entitlement (a paid team) and an
// APNs key on the Worker. See README "Background updates".
import ActivityKit
import Foundation

@MainActor
final class LiveActivityManager: ObservableObject {
    typealias Attrs = GravelTimesActivityAttributes

    @Published private(set) var activities: [Activity<Attrs>] = []
    /// activity id -> push token (hex), when requested
    @Published private(set) var pushTokens: [String: String] = [:]
    /// activity id -> where its token stands with the Worker ("registered", or the error)
    @Published private(set) var tokenStatus: [String: String] = [:]
    /// this device's push-to-start token (hex) and where it stands with the Worker
    @Published private(set) var startToken: String?
    @Published private(set) var startStatus: String?
    @Published var lastError: String?
    @Published private(set) var lastPoll: Date?

    private let settings: AppSettings
    private var feed: LiveFeed
    private var core: CoreModel?
    private var pollTask: Task<Void, Never>?
    private var tokenTasks: [String: Task<Void, Never>] = [:]

    init(settings: AppSettings) {
        self.settings = settings
        feed = LiveFeed(base: settings.feedURL)
        refresh()
        for a in activities { watchToken(a) }
        // activities started by the Worker's push arrive here (iOS wakes the app for it): register their
        // update tokens like any other
        Task { [weak self] in
            for await activity in Activity<Attrs>.activityUpdates {
                self?.refresh()
                self?.watchToken(activity)
            }
        }
        if #available(iOS 17.2, *) {
            Task { [weak self] in
                for await data in Activity<Attrs>.pushToStartTokenUpdates {
                    self?.startToken = data.map { String(format: "%02x", $0) }.joined()
                    await self?.registerStartToken()
                }
            }
        }
    }

    // MARK: - starting by push (followed competitors)

    /// the web page's Lock Screen picks (on load and on every change): who gets an automatic Live Activity
    /// Sent to the Worker every time, not only on a change: a registration lost on the Worker's side (or one
    /// that failed) is repaired by the next page load. One request at a time, in order, so an off-then-on can't
    /// reach the Worker as on-then-off.
    func setLockScreen(_ uids: [Int]) {
        settings.lockScreenUids = Array(Set(uids)).sorted()
        let prev = registering
        registering = Task { await prev?.value; await registerStartToken() }
    }
    private var registering: Task<Void, Never>?

    /// tell the Worker which competitors to start Live Activities for on this device (none = stop)
    func registerStartToken() async {
        guard let token = startToken else { startStatus = "no start token yet (needs iOS 17.2 and the push entitlement)"; return }
        let uids = settings.lockScreenUids
        do {
            var body: [String: Any] = ["token": token, "env": Self.apnsEnv, "uids": uids]
            if let alert = PushNotifications.shared.token { body["alert"] = alert }
            let (status, reply) = try await post("la/start-token", body)
            if status == 200 {
                startStatus = uids.isEmpty ? "no Lock Screen picks" : "on for \(uids.count) Lock Screen \(uids.count == 1 ? "pick" : "picks")"
            } else {
                startStatus = "not registered: \((reply["error"] as? String) ?? "HTTP \(status)")"
            }
        } catch {
            startStatus = "not registered: \(error.localizedDescription)"
        }
    }

    var enabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    /// the feed address changed (settings): start over with no cached copies
    func feedChanged() {
        feed = LiveFeed(base: settings.feedURL)
    }

    private func model() throws -> CoreModel {
        if let core { return core }
        let c = try CoreModel()
        core = c
        return c
    }

    private func refresh() {
        activities = Activity<Attrs>.activities.filter { $0.activityState == .active || $0.activityState == .stale }
    }

    // MARK: - picker data

    struct SlotRally: Identifiable {
        let slot: Int
        let summary: RallySummary
        var id: Int { slot }
    }

    /// the rallies in live slots 1-4 right now
    func liveRallies() async -> [SlotRally] {
        var out: [SlotRally] = []
        let uids = await feed.uids()
        for slot in 1...4 {
            do {
                let f = try await feed.liveFile(slot: slot)
                if let s = try model().summary(live: f.body, uids: uids) { out.append(SlotRally(slot: slot, summary: s)) }
            } catch {
                lastError = "Slot \(slot): \(error.localizedDescription)"
            }
        }
        return out
    }

    // MARK: - start / end

    func start(slot: Int, car: String) async {
        lastError = nil
        guard enabled else { lastError = "Live Activities are off for Gravel Times (Settings → Gravel Times)."; return }
        do {
            let file = try await feed.liveFile(slot: slot)
            let snap = try model().snapshot(live: file.body, uids: await feed.uids(), car: car)
            guard snap.ok, let rally = snap.rally, let c = snap.car, var state = snap.state else {
                lastError = snap.reason == "no-car" ? "Car #\(car) isn't in that rally." : "No rally in live slot \(slot)."
                return
            }
            if let m = file.modified { state.updatedAt = m }
            // one activity per car
            for a in Activity<Attrs>.activities where a.attributes.slot == slot && a.attributes.carNumber == c.number {
                await a.end(nil, dismissalPolicy: .immediate)
            }
            let attrs = Attrs(rallyTitle: rally.title, rallySlug: rally.slug, slot: slot, carNumber: c.number,
                              driver: c.driver, codriver: c.codriver, carClass: c.carClass, pool: c.pool)
            let content = ActivityContent(state: state, staleDate: nil)
            let activity: Activity<Attrs>
            do {
                activity = try Activity.request(attributes: attrs, content: content, pushType: settings.requestPushToken ? .token : nil)
            } catch where settings.requestPushToken {
                // no push entitlement (a free Personal Team build): follow without a push token
                activity = try Activity.request(attributes: attrs, content: content, pushType: nil)
            }
            watchToken(activity)
            refresh()
            startPolling()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func end(_ activity: Activity<Attrs>) async {
        await activity.end(nil, dismissalPolicy: .immediate)
        await unregister(activity)
        refresh()
    }

    func endAll() async {
        for a in Activity<Attrs>.activities { await end(a) }
    }

    private func watchToken(_ activity: Activity<Attrs>) {
        guard tokenTasks[activity.id] == nil else { return }
        // dismissed from the Lock Screen (or ended by iOS): stop the Worker's pushes for it
        Task { [weak self] in
            for await state in activity.activityStateUpdates where state == .dismissed || state == .ended {
                await self?.unregister(activity)
                self?.refresh()
                break
            }
        }
        tokenTasks[activity.id] = Task { [weak self] in
            for await data in activity.pushTokenUpdates {
                let hex = data.map { String(format: "%02x", $0) }.joined()
                print("Live Activity push token for #\(activity.attributes.carNumber): \(hex)")
                self?.pushTokens[activity.id] = hex
                await self?.register(activity, token: hex)
            }
        }
    }

    // MARK: - the Worker (background updates by push)

    private static let apnsEnv = APNsEnvironment.current

    private func register(_ activity: Activity<Attrs>, token: String) async {
        let a = activity.attributes
        var body: [String: Any] = ["token": token, "env": Self.apnsEnv, "slot": a.slot, "car": a.carNumber, "slug": a.rallySlug]
        // this phone's alert token: while the activity runs, the Worker sends it no plain alert for this car
        if let alert = PushNotifications.shared.token { body["alert"] = alert }
        do {
            let (status, reply) = try await post("la/register", body)
            tokenStatus[activity.id] = status == 200 ? "registered" : "not registered: \((reply["error"] as? String) ?? "HTTP \(status)")"
        } catch {
            tokenStatus[activity.id] = "not registered: \(error.localizedDescription)"
        }
    }

    /// stop the Worker's pushes for an activity that ended here (it also drops tokens after 12 h)
    private func unregister(_ activity: Activity<Attrs>) async {
        tokenTasks[activity.id]?.cancel()
        tokenTasks[activity.id] = nil
        tokenStatus[activity.id] = nil
        guard let token = pushTokens.removeValue(forKey: activity.id) else { return }
        _ = try? await post("la/end", ["token": token])
    }

    private func post(_ path: String, _ body: [String: Any]) async throws -> (Int, [String: Any]) {
        var req = URLRequest(url: settings.workerURL.appendingPathComponent(path), timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, res) = try await URLSession.shared.data(for: req)
        let reply = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        return ((res as? HTTPURLResponse)?.statusCode ?? 0, reply)
    }

    // MARK: - polling (while the app runs)

    func startPolling() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let more = await self.pollOnce()
                if !more { break }
                try? await Task.sleep(for: .seconds(15))
            }
            self?.pollTask = nil
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    /// one check of every slot with an activity; false when there's nothing left to follow
    @discardableResult
    func pollOnce() async -> Bool {
        refresh()
        guard !activities.isEmpty else { return false }
        lastPoll = Date()
        for slot in Set(activities.map(\.attributes.slot)) {
            do {
                let file = try await feed.liveFile(slot: slot)
                guard file.changed else { continue }
                let uids = await feed.uids()
                for a in activities where a.attributes.slot == slot {
                    let snap = try model().snapshot(live: file.body, uids: uids, car: a.attributes.carNumber)
                    // the slot emptied or holds a different rally now: the rally is over
                    guard snap.ok, snap.rally?.slug == a.attributes.rallySlug, var state = snap.state else {
                        await a.end(ActivityContent(state: a.content.state, staleDate: nil), dismissalPolicy: .default)
                        await unregister(a)
                        continue
                    }
                    if let m = file.modified { state.updatedAt = m }
                    if state != a.content.state {
                        await a.update(ActivityContent(state: state, staleDate: nil))
                    }
                }
                lastError = nil
            } catch {
                lastError = error.localizedDescription
            }
        }
        refresh()
        return !activities.isEmpty
    }
}
