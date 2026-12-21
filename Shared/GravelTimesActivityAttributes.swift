// The Live Activity's data, shared by the app (which starts and updates it) and the widget extension
// (which draws it on the Lock Screen and in the Dynamic Island).
//
// ContentState is what changes during the rally. It's filled from App/JS/activity.js's activityState(),
// i.e. the web app's own model.js, so positions match the web app exactly. Keep it small: ActivityKit
// allows 4 KB, a typical state is ~600 bytes of JSON.
//
// When updates later come by push (APNs, from the Cloudflare Worker), the push's "content-state" must be
// this ContentState as JSON, decoded with ActivityKit's default JSONDecoder: Dates as seconds since
// 2001-01-01 (Date's default Codable form), not ISO strings.
import ActivityKit
import Foundation

struct GravelTimesActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        /// the car's most recent stage time
        var lastStage: StageResult?
        /// standings after the last stage anyone has a time on
        var overall: Overall?
        /// the car is on a stage right now (the source's "cars on stage" list)
        var onStage: OnStage?
        /// the car's next stage, when it isn't on one and hasn't retired
        var next: NextStage?
        var retired: Retired?
        var stagesDone: Int
        /// when the source last changed the live file
        var updatedAt: Date

        struct StageResult: Codable, Hashable {
            var num: Int
            var name: String
            var time: String
            var pos: Int?
            var classPos: Int?
            /// red on the source: RAR / DNF on the stage
            var red: Bool
        }

        struct Overall: Codable, Hashable {
            var pos: Int
            var classPos: Int?
            /// "ok", "pending" (still waiting for its time on the latest stage) or "out"
            var status: String
            var total: String?
            var gapLeader: String?
            /// standings are after this stage number
            var through: Int
        }

        struct OnStage: Codable, Hashable {
            var num: Int
            var name: String
            var length: Double
            var startedAt: Date?
            var mi: Double?
        }

        struct NextStage: Codable, Hashable {
            var num: Int
            var name: String
            var firstCar: Date?
        }

        struct Retired: Codable, Hashable {
            var stage: Int
            var reason: String
        }
    }

    // fixed for the life of the activity
    var rallyTitle: String
    var rallySlug: String
    /// live slot 1-4 (the source's live/eventN.json)
    var slot: Int
    var carNumber: String
    var driver: String
    var codriver: String
    var carClass: String
    /// "National" / "Regional" / "" -- positions are within this pool, as in the web app
    var pool: String
}

// MARK: - wording, shared by the Lock Screen, the Dynamic Island and the app's own list

extension GravelTimesActivityAttributes {
    var crew: String { codriver.isEmpty ? driver : "\(driver) / \(codriver)" }

    /// opens the car's team page in the app (handled by the app's onOpenURL)
    var teamURL: URL? { URL(string: "graveltimes://r/live-\(slot)/team/\(carNumber.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? carNumber)") }
}

extension GravelTimesActivityAttributes.ContentState {
    /// "P5", "OUT", or "–" before any times
    var positionShort: String {
        if retired != nil || overall?.status == "out" { return "OUT" }
        guard let o = overall else { return "–" }
        return "P\(o.pos)"
    }

    /// "P5 overall · P2 O4WD", "Retired on SS4", "P33 · awaiting SS8"
    func overallLine(carClass: String) -> String {
        if let r = retired { return r.reason.isEmpty ? "Retired on SS\(r.stage)" : "Retired on SS\(r.stage): \(r.reason)" }
        guard let o = overall else { return "No times yet" }
        if o.status == "out" { return "Out of the rally" }
        var s = "P\(o.pos) overall"
        if let c = o.classPos { s += " · P\(c) \(carClass)" }
        if o.status == "pending" { s += " · awaiting SS\(o.through)" }
        return s
    }

    /// "SS4 Height o Land 6:42.9 · 3rd" (or "… · DNF on stage")
    var lastStageLine: String? {
        guard let l = lastStage else { return nil }
        var s = "SS\(l.num) \(l.name) \(l.time)"
        if l.red { s += " · DNF on stage" } else if let p = l.pos { s += " · \(ordinal(p))" }
        return s
    }
}

func ordinal(_ n: Int) -> String {
    let v = n % 100
    let suffix = (11...13).contains(v) ? "th" : (n % 10 == 1 ? "st" : n % 10 == 2 ? "nd" : n % 10 == 3 ? "rd" : "th")
    return "\(n)\(suffix)"
}
