// The web app (graveltimes.com) in a WKWebView, plus a small bridge so the web page can ask for a Live
// Activity:
//   window.GravelTimesNative            -> { liveActivities: true, version: 2, push: true, pushPermission,
//                                           pushToken: {token, env} | absent }   (present only in this app)
//   window.webkit.messageHandlers.gravelTimes.postMessage({ action: 'follows', uids, lockScreen })
//   window.webkit.messageHandlers.gravelTimes.postMessage({ action: 'requestPush' })  -> window.__gtPush({token, env, permission})
//   window.webkit.messageHandlers.gravelTimes.postMessage({ action: 'startLiveActivity', slot: 1, car: '24' })
//   window.webkit.messageHandlers.gravelTimes.postMessage({ action: 'endLiveActivities' })
//   window.webkit.messageHandlers.gravelTimes.postMessage({ action: 'openLiveActivities' })   (the native sheet)
//   { action: 'store', key, value }: sent by WebStore's startup script, not the page (Keychain backup)
// The web app doesn't use these yet; it can show a "Follow on Lock Screen" button when GravelTimesNative
// is defined. Links to other sites (RallySafe map, event websites) open in Safari.
import SwiftUI
import WebKit

struct WebView: UIViewRepresentable {
    let initialURL: URL
    /// testing only: the Worker the page should call (set as localStorage.workerApi before its scripts run)
    var pageWorker: String? = nil
    /// set to load a URL (deep links, settings changes); cleared once loaded
    @Binding var load: URL?
    /// JavaScript to run in the page (answers to the page, permission changes); cleared once run
    @Binding var js: String?
    var onURLChange: (URL?) -> Void
    var onMessage: ([String: Any]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let ucc = WKUserContentController()
        installScripts(ucc)
        ucc.add(WeakMessageHandler(context.coordinator), name: "gravelTimes")
        let config = WKWebViewConfiguration()
        config.userContentController = ucc
        let wv = WKWebView(frame: .zero, configuration: config)
        wv.navigationDelegate = context.coordinator
        wv.uiDelegate = context.coordinator
        wv.allowsBackForwardNavigationGestures = true
        #if DEBUG
        wv.isInspectable = true // Safari → Develop → <your iPhone> to debug the page
        #endif
        context.coordinator.urlObservation = wv.observe(\.url, options: [.new]) { [weak coordinator = context.coordinator] wv, _ in
            coordinator?.parent.onURLChange(wv.url)
        }
        wv.load(URLRequest(url: initialURL))
        return wv
    }

    /// the startup scripts, made again whenever SwiftUI updates the view (notification permission or token
    /// changed): a later page load (a notification tap, a reload) must see the current values, not the ones
    /// from when the web view was created
    fileprivate func installScripts(_ ucc: WKUserContentController) {
        ucc.removeAllUserScripts()
        // the Keychain backup of key localStorage values (WebStore.swift): restore what's missing, report changes
        ucc.addUserScript(WKUserScript(source: WebStore.shared.script(host: initialURL.host), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        // notifications state (PushNotifications.swift) merged in, so push.js knows the permission and token
        ucc.addUserScript(WKUserScript(source: "window.GravelTimesNative = Object.assign({ liveActivities: true, version: 2 }, \(PushNotifications.shared.pageState));",
                                       injectionTime: .atDocumentStart, forMainFrameOnly: true))
        // testing only: point the page at another Worker (e.g. staging); nothing set = the page's default
        let pw = (pageWorker ?? "").replacingOccurrences(of: "'", with: "")
        ucc.addUserScript(WKUserScript(source: pw.isEmpty ? "try { localStorage.removeItem('workerApi') } catch (e) {}" : "try { localStorage.setItem('workerApi', '\(pw)') } catch (e) {}",
                                       injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }

    func updateUIView(_ wv: WKWebView, context: Context) {
        context.coordinator.parent = self
        installScripts(wv.configuration.userContentController)
        if let url = load {
            wv.load(URLRequest(url: url))
            DispatchQueue.main.async { load = nil }
        }
        if let script = js {
            wv.evaluateJavaScript(script)
            DispatchQueue.main.async { js = nil }
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        var parent: WebView
        var urlObservation: NSKeyValueObservation?
        init(_ parent: WebView) { self.parent = parent }

        func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any] else { return }
            if body["action"] as? String == "store", let key = body["key"] as? String {
                // only from the web app itself
                guard message.frameInfo.isMainFrame,
                      WebStore.site(message.frameInfo.request.url?.host) == WebStore.site(parent.initialURL.host) else { return }
                WebStore.shared.set(key, body["value"] as? String)
                // the next page load must restore the new value (or not restore a removed one)
                if let ucc = message.webView?.configuration.userContentController { parent.installScripts(ucc) }
                return
            }
            parent.onMessage(body)
        }

        // other sites open in Safari; the web app itself (same host) stays here
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if let url = action.request.url, action.navigationType == .linkActivated,
               url.host != nil, url.host != webView.url?.host {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        // target="_blank" / window.open: Safari
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = action.request.url { UIApplication.shared.open(url) }
            return nil
        }
    }
}

/// WKUserContentController keeps its handlers alive; this breaks the cycle with the coordinator
private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(ucc, didReceive: message)
    }
}
