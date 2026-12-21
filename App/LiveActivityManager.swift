// Starts, updates and ends the Live Activities (one per followed car).
//
// Updates, phase 1 (this file): the app polls the car's live file every 15 s while it's running and
// updates the activity itself. iOS suspends the app soon after it leaves the screen, so with the app
// closed the Lock Screen shows the last state with its "updated … ago" line.
// Phase 2 (not built): the Cloudflare Worker, which already polls the live files and diffs them for
// notifications, sends APNs Live Activity pushes to each activity's push token, so it updates with the
// app closed. The tokens are already requested and shown in the app (Settings → push token) for testing
// with APNs by hand. See README "Background updates".
import ActivityKit
import Foundation

@MainActor
final class LiveActivityManager: ObservableObject {
    typealias Attrs = GravelTimesActivityAttributes

    @Published private(set) var activities: [Activity<Attrs>] = []
    /// activity id -> push token (hex), when requested
    @Published private(set) var pushTokens: [String: String] = [:]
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
        tokenTasks[activity.id]?.cancel()
        refresh()
    }

    func endAll() async {
        for a in Activity<Attrs>.activities { await end(a) }
    }

    private func watchToken(_ activity: Activity<Attrs>) {
        guard tokenTasks[activity.id] == nil else { return }
        tokenTasks[activity.id] = Task { [weak self] in
            for await data in activity.pushTokenUpdates {
                let hex = data.map { String(format: "%02x", $0) }.joined()
                print("Live Activity push token for #\(activity.attributes.carNumber): \(hex)")
                self?.pushTokens[activity.id] = hex
            }
        }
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
