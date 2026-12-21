// Reads the live files the same way the web app does: <base>/live/event1-4.json, where base is
// https://www.graveltimes.com/data/ (the site's edge-cached relay) or, for testing, a replay server on
// your computer: http://<computer-ip>:8799/data/ (stage-times tools/replay-server.mjs).
// Conditional requests (If-None-Match / If-Modified-Since): an unchanged file is a cheap 304.
import Foundation

actor LiveFeed {
    static let defaultBase = URL(string: "https://www.graveltimes.com/data/")!

    struct File {
        let body: String
        /// the source's Last-Modified
        let modified: Date?
        /// false when the server said 304 (same as the last copy)
        let changed: Bool
    }

    let base: URL
    private var cache: [Int: (etag: String?, lastModified: String?, file: File)] = [:]
    private var uidsCache: (text: String, at: Date)?
    private let session: URLSession

    init(base: URL) {
        self.base = base
        let config = URLSessionConfiguration.default
        config.requestCachePolicy = .reloadIgnoringLocalCacheData // we do our own conditional requests
        config.timeoutIntervalForRequest = 15
        session = URLSession(configuration: config)
    }

    func liveFile(slot: Int) async throws -> File {
        var req = URLRequest(url: base.appendingPathComponent("live/event\(slot).json"))
        let prev = cache[slot]
        if let e = prev?.etag { req.setValue(e, forHTTPHeaderField: "If-None-Match") }
        if let m = prev?.lastModified { req.setValue(m, forHTTPHeaderField: "If-Modified-Since") }
        let (data, res) = try await session.data(for: req)
        guard let http = res as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 304, let prev { return File(body: prev.file.body, modified: prev.file.modified, changed: false) }
        guard http.statusCode == 200 else { throw URLError(.badServerResponse, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode) for live/event\(slot).json"]) }
        let body = String(decoding: data, as: UTF8.self)
        let lm = http.value(forHTTPHeaderField: "Last-Modified")
        let file = File(body: body, modified: lm.flatMap(Self.httpDate), changed: body != prev?.file.body)
        cache[slot] = (http.value(forHTTPHeaderField: "ETag"), lm, file)
        return file
    }

    /// competitor names (uidsSmall.json, ~185 KB): fetched at most once a day, kept on disk
    func uids() async -> String? {
        if let c = uidsCache, Date().timeIntervalSince(c.at) < 86_400 { return c.text }
        let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("uidsSmall.json")
        if let attrs = try? FileManager.default.attributesOfItem(atPath: file.path),
           let at = attrs[.modificationDate] as? Date, Date().timeIntervalSince(at) < 86_400,
           let text = try? String(contentsOf: file, encoding: .utf8) {
            uidsCache = (text, at)
            return text
        }
        do {
            let (data, res) = try await session.data(from: base.appendingPathComponent("uidsSmall.json"))
            guard (res as? HTTPURLResponse)?.statusCode == 200 else { return uidsCache?.text }
            let text = String(decoding: data, as: UTF8.self)
            try? data.write(to: file)
            uidsCache = (text, Date())
            return text
        } catch {
            return uidsCache?.text ?? (try? String(contentsOf: file, encoding: .utf8)) // stale names beat none
        }
    }

    private static let httpFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "GMT")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return f
    }()

    static func httpDate(_ s: String) -> Date? { httpFormatter.date(from: s) }
}
