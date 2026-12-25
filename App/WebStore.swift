// A backup of the web page's important localStorage values in the iPhone Keychain, so they outlive deleting
// the app (a WKWebView's storage lives in the app's container and goes with it; Keychain items stay), e.g.
// switching between a debug build and TestFlight. The page itself is unchanged: a startup script puts back any
// backed-up key that localStorage is missing, then reports every later change of those keys
// ({action: 'store', key, value | null}), which WebView's coordinator hands to `set`.
import Foundation
import Security

final class WebStore {
    static let shared = WebStore()

    /// the localStorage keys worth keeping: sync session + code, follows, settings, per-competitor alert
    /// choices, and this phone's push registration
    static let keys = ["syncSession", "favUids", "settings", "alertMuted", "lockScreen", "alertsChosen", "pushDevice", "homeSide"]
    private static let maxValue = 32 * 1024

    private let service = "com.graveltimes.app.webstore", account = "localStorage"
    private(set) var values: [String: String] = [:]

    private init() { values = load() }

    func set(_ key: String, _ value: String?) {
        guard Self.keys.contains(key), (value?.utf8.count ?? 0) <= Self.maxValue, values[key] != value else { return }
        values[key] = value
        save()
    }

    /// runs at document start, before the page's own scripts; only on the web app's own host
    func script(host: String?) -> String {
        let site = (try? JSONSerialization.data(withJSONObject: [Self.site(host)])).flatMap { String(data: $0, encoding: .utf8) } ?? "[\"\"]"
        let saved = (try? JSONSerialization.data(withJSONObject: values)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        let keys = (try? JSONSerialization.data(withJSONObject: Self.keys)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        return """
        (function () {
          try {
            if (location.hostname.replace(/^www\\./, '') !== \(site)[0]) return;
            var saved = \(saved), keys = \(keys), ls = window.localStorage, P = Storage.prototype;
            var set = P.setItem, remove = P.removeItem;
            Object.keys(saved).forEach(function (k) { if (ls.getItem(k) === null) set.call(ls, k, saved[k]); });
            var tell = function (key, value) {
              try { window.webkit.messageHandlers.gravelTimes.postMessage({ action: 'store', key: key, value: value }); } catch (e) {}
            };
            P.setItem = function (k, v) { set.call(this, k, v); if (this === ls && keys.indexOf(String(k)) >= 0) tell(String(k), String(v)); };
            P.removeItem = function (k) { remove.call(this, k); if (this === ls && keys.indexOf(String(k)) >= 0) tell(String(k), null); };
            // back up what's already there (values saved before this build, or by an older page)
            keys.forEach(function (k) { var v = ls.getItem(k); if (v !== null && v !== saved[k]) tell(k, v); });
          } catch (e) {}
        })();
        """
    }

    /// a host without "www.", for comparing graveltimes.com with www.graveltimes.com
    static func site(_ host: String?) -> String { (host ?? "").lowercased().replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression) }

    // MARK: Keychain (one generic-password item holding a JSON object; not synced to iCloud, kept across
    // app deletion, readable after the first unlock so a background launch can use it)

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    private func load() -> [String: String] {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data,
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: String] else { return [:] }
        return dict.filter { Self.keys.contains($0.key) }
    }

    private func save() {
        guard let data = try? JSONSerialization.data(withJSONObject: values) else { return }
        let attrs: [String: Any] = [kSecValueData as String: data,
                                    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        if SecItemUpdate(query as CFDictionary, attrs as CFDictionary) == errSecItemNotFound {
            SecItemAdd(query.merging(attrs) { $1 } as CFDictionary, nil)
        }
    }
}
