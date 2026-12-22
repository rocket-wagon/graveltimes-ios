// Runs the web app's scoring code (JS/model.js and JS/activity-core.js, synced from stage-times by scripts/sync-model.sh)
// through JS/activity.js in JavaScriptCore, so the Live Activity's positions are exactly the web app's.
// Not thread-safe: use from the main actor only (LiveActivityManager does).
import Foundation
import JavaScriptCore

enum CoreError: LocalizedError {
    case noContext, missingScript(String), noResult, script(String)
    var errorDescription: String? {
        switch self {
        case .noContext: return "JavaScriptCore unavailable"
        case .missingScript(let n): return "\(n).js missing from the app bundle"
        case .noResult: return "no result from activity.js"
        case .script(let m): return "JavaScript error: \(m)"
        }
    }
}

@MainActor
final class CoreModel {
    private let context: JSContext
    private var lastException: String?

    init() throws {
        guard let ctx = JSContext() else { throw CoreError.noContext }
        context = ctx
        ctx.exceptionHandler = { [weak self] _, ex in self?.lastException = ex?.toString() }
        for name in ["model", "activity-core", "activity"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "js"),
                  let src = try? String(contentsOf: url, encoding: .utf8) else { throw CoreError.missingScript(name) }
            ctx.evaluateScript(src, withSourceURL: url)
            if let ex = lastException { throw CoreError.script("\(name).js: \(ex)") }
        }
    }

    private func call(_ fn: String, _ args: [Any]) throws -> Data {
        lastException = nil
        let out = context.objectForKeyedSubscript(fn)?.call(withArguments: args)
        if let ex = lastException { throw CoreError.script(ex) }
        guard let s = out?.toString(), let data = s.data(using: .utf8) else { throw CoreError.noResult }
        return data
    }

    func snapshot(live: String, uids: String?, car: String) throws -> ActivitySnapshot {
        try ActivitySnapshot.decoder.decode(ActivitySnapshot.self, from: call("activityState", [live, uids ?? NSNull(), car]))
    }

    /// nil for an empty slot
    func summary(live: String, uids: String?) throws -> RallySummary? {
        try ActivitySnapshot.decoder.decode(RallySummary?.self, from: call("rallySummary", [live, uids ?? NSNull()]))
    }
}

/// activity.js activityState() output
struct ActivitySnapshot: Decodable {
    let ok: Bool
    /// when !ok: "no-rally" (slot empty / not a rally) or "no-car" (not entered)
    let reason: String?
    let rally: Rally?
    let car: Car?
    let state: GravelTimesActivityAttributes.ContentState?

    struct Rally: Decodable { let title: String; let slug: String; let startDate: String; let stageCount: Int }
    struct Car: Decodable { let number: String; let driver: String; let codriver: String; let carClass: String; let carModel: String; let pool: String }

    /// ISO 8601 dates, with or without fractional seconds (JS toISOString() has them)
    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        let frac = ISO8601DateFormatter()
        frac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            if let date = frac.date(from: s) ?? plain.date(from: s) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "bad date \(s)"))
        }
        return d
    }()
}

/// activity.js rallySummary() output: the car picker
struct RallySummary: Decodable {
    let title: String
    let slug: String
    let cars: [Car]
    struct Car: Decodable, Hashable, Identifiable {
        let number: String
        let driver: String
        let codriver: String
        let carClass: String
        var id: String { number }
        var label: String { "#\(number) \(codriver.isEmpty ? driver : "\(driver) / \(codriver)") · \(carClass)" }
    }
}
