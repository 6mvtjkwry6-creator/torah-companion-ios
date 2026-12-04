import SwiftUI
import WebKit
import UIKit

private let siteURL = URL(string: "https://www.torahcompanion.org/")!
private let cream = Color(red: 0.969, green: 0.945, blue: 0.902)
import SwiftUI
import WebKit
import UIKit

private let siteURL = URL(string: "https://www.torahcompanion.org/")!
private let cream = Color(red: 0.969, green: 0.945, blue: 0.902)
private let navy = Color(red: 0.106, green: 0.255, blue: 0.569)

struct ShellView: View {
    @StateObject private var model = ShellModel()

    var body: some View {
        ZStack {
            cream.ignoresSafeArea()
            WebContainer(webView: model.webView)
            if model.isLoading && !model.hasLoadedOnce && !model.failed {
                ProgressView().tint(navy).scaleEffect(1.3)
            }
            if model.failed && !model.hasLoadedOnce {
                VStack(spacing: 14) {
                    Image(systemName: "wifi.slash")
                        .font(.system(size: 34, weight: .light))
                        .foregroundColor(navy)
                    Text("You're offline")
                        .font(.system(size: 22, weight: .semibold, design: .serif))
                        .foregroundColor(navy)
                    Text("Torah Companion needs a connection to open your study. Check your internet and try again.")
                        .font(.system(size: 15))
                        .multilineTextAlignment(.center)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 32)
                    Button("Try again") { model.load() }
                        .font(.system(size: 16, weight: .semibold))
                        .padding(.horizontal, 28)
                        .padding(.vertical, 12)
                        .background(navy)
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                }
                .padding()
                .background(cream)
            }
        }
    }
}

struct WebContainer: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

/// Keeps the script-message handler from retaining the model.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(c, didReceive: message)
    }
}

final class ShellModel: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    @Published var isLoading = true
    @Published var failed = false
    @Published var hasLoadedOnce = false

    let webView: WKWebView
    private let store = IAPStore()

    override init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.websiteDataStore = .default()
        config.applicationNameForUserAgent = "TorahCompanionApp/1.0"
        let controller = WKUserContentController()
        config.userContentController = controller
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        // Exposes window.webkit.messageHandlers.tcIap to the page: that is how the site knows
        // it is running inside the iPhone app and can offer Apple In-App Purchase.
        controller.add(WeakHandler(self), name: "tcIap")
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.isOpaque = false
        webView.backgroundColor = UIColor(red: 0.969, green: 0.945, blue: 0.902, alpha: 1)
        webView.scrollView.backgroundColor = UIColor(red: 0.969, green: 0.945, blue: 0.902, alpha: 1)
        webView.allowsBackForwardNavigationGestures = true
        // The iPhone app never loads advertising or analytics scripts (no tracking).
        // Block them before the first page load.
        let hosts = ["googletagmanager.com", "google-analytics.com", "googlesyndication.com",
                     "doubleclick.net", "googleadservices.com", "connect.facebook.net", "facebook.com/tr"]
        var parts: [String] = []
        for h in hosts {
            let escaped = h.replacingOccurrences(of: ".", with: "\\\\.")
            parts.append("{\"trigger\":{\"url-filter\":\".*" + escaped + ".*\"},\"action\":{\"type\":\"block\"}}")
        }
        let rules = "[" + parts.joined(separator: ",") + "]"
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "tcNoTracking", encodedContentRuleList: rules) { [weak self] list, _ in
            DispatchQueue.main.async {
                if let list = list { self?.webView.configuration.userContentController.add(list) }
                self?.load()
            }
        }
    }

    func load() {
        failed = false
        isLoading = true
        webView.load(URLRequest(url: siteURL, cachePolicy: .reloadRevalidatingCacheData, timeoutInterval: 30))
    }

    // MARK: Which addresses stay inside the app

    private func isInternal(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        let allowed = ["torahcompanion.org", "base44.app", "base44.com", "apple.com", "icloud.com"]
        return allowed.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.allow); return }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "mailto" || scheme == "tel" {
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        guard scheme == "http" || scheme == "https" else { decisionHandler(.allow); return }
        // Embedded frames (for example Sign in with Apple) are left alone.
        if navigationAction.targetFrame?.isMainFrame == false { decisionHandler(.allow); return }
        if isInternal(url) { decisionHandler(.allow); return }
        UIApplication.shared.open(url)
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            if isInternal(url) { webView.load(URLRequest(url: url)) } else { UIApplication.shared.open(url) }
        }
        return nil
    }

    // MARK: Load state

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        failed = false
        hasLoadedOnce = true
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { handle(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { handle(error) }

    private func handle(_ error: Error) {
        if (error as NSError).code == NSURLErrorCancelled { return }
        isLoading = false
        failed = true
    }

    // MARK: JavaScript dialogs (alert / confirm used by the site)

    private func topController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        if let top = topController() { top.present(alert, animated: true) } else { completionHandler() }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        if let top = topController() { top.present(alert, animated: true) } else { completionHandler(false) }
    }

    // MARK: Purchase bridge

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let rawId = body["id"] as? String,
              let action = body["action"] as? String else { return }
        let id = rawId.filter { $0.isLetter || $0.isNumber }
        Task { @MainActor in
            let result: [String: Any]
            switch action {
            case "products": result = await self.store.products()
            case "purchase": result = await self.store.purchase(body["productId"] as? String ?? "")
            case "restore": result = await self.store.restore()
            case "sync": result = await self.store.entitlements()
            default: result = ["error": "unknown_action"]
            }
            self.reply(id, result)
        }
    }

    private func reply(_ id: String, _ payload: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.__tcIapReply('\(id)', \(json));", completionHandler: nil)
    }
}
private let navy = Color(red: 0.106, green: 0.255, blue: 0.569)

struct ShellView: View {
    @StateObject private var model = ShellModel()

    var body: some View {
        ZStack {
            cream.ignoresSafeArea()
            WebContainer(webView: model.webView)
            if model.isLoading && !model.hasLoadedOnce && !model.failed {
                ProgressView().tint(navy).scaleEffect(1.3)
            }
            if model.failed && !model.hasLoadedOnce {
                VStack(spacing: 14) {
                    Image(systemName: "wifi.slash")
                        .font(.system(size: 34, weight: .light))
                        .foregroundColor(navy)
                    Text("You're offline")
                        .font(.system(size: 22, weight: .semibold, design: .serif))
                        .foregroundColor(navy)
                    Text("Torah Companion needs a connection to open your study. Check your internet and try again.")
                        .font(.system(size: 15))
                        .multilineTextAlignment(.center)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 32)
                    Button("Try again") { model.load() }
                        .font(.system(size: 16, weight: .semibold))
                        .padding(.horizontal, 28)
                        .padding(.vertical, 12)
                        .background(navy)
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                }
                .padding()
                .background(cream)
            }
        }
    }
}

struct WebContainer: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

/// Keeps the script-message handler from retaining the model.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(c, didReceive: message)
    }
}

final class ShellModel: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    @Published var isLoading = true
    @Published var failed = false
    @Published var hasLoadedOnce = false

    let webView: WKWebView
    private let store = IAPStore()

    override init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.websiteDataStore = .default()
        config.applicationNameForUserAgent = "TorahCompanionApp/1.0"
        let controller = WKUserContentController()
        config.userContentController = controller
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        // Exposes window.webkit.messageHandlers.tcIap to the page: that is how the site knows
        // it is running inside the iPhone app and can offer Apple In-App Purchase.
        controller.add(WeakHandler(self), name: "tcIap")
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.isOpaque = false
        webView.backgroundColor = UIColor(red: 0.969, green: 0.945, blue: 0.902, alpha: 1)
        webView.scrollView.backgroundColor = UIColor(red: 0.969, green: 0.945, blue: 0.902, alpha: 1)
        webView.allowsBackForwardNavigationGestures = true
        load()
    }

    func load() {
        failed = false
        isLoading = true
        webView.load(URLRequest(url: siteURL, cachePolicy: .reloadRevalidatingCacheData, timeoutInterval: 30))
    }

    // MARK: Which addresses stay inside the app

    private func isInternal(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        let allowed = ["torahcompanion.org", "base44.app", "base44.com", "apple.com", "icloud.com"]
        return allowed.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.allow); return }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "mailto" || scheme == "tel" {
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        guard scheme == "http" || scheme == "https" else { decisionHandler(.allow); return }
        // Embedded frames (for example Sign in with Apple) are left alone.
        if navigationAction.targetFrame?.isMainFrame == false { decisionHandler(.allow); return }
        if isInternal(url) { decisionHandler(.allow); return }
        UIApplication.shared.open(url)
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            if isInternal(url) { webView.load(URLRequest(url: url)) } else { UIApplication.shared.open(url) }
        }
        return nil
    }

    // MARK: Load state

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        failed = false
        hasLoadedOnce = true
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { handle(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { handle(error) }

    private func handle(_ error: Error) {
        if (error as NSError).code == NSURLErrorCancelled { return }
        isLoading = false
        failed = true
    }

    // MARK: JavaScript dialogs (alert / confirm used by the site)

    private func topController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        if let top = topController() { top.present(alert, animated: true) } else { completionHandler() }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        if let top = topController() { top.present(alert, animated: true) } else { completionHandler(false) }
    }

    // MARK: Purchase bridge

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let rawId = body["id"] as? String,
              let action = body["action"] as? String else { return }
        let id = rawId.filter { $0.isLetter || $0.isNumber }
        Task { @MainActor in
            let result: [String: Any]
            switch action {
            case "products": result = await self.store.products()
            case "purchase": result = await self.store.purchase(body["productId"] as? String ?? "")
            case "restore": result = await self.store.restore()
            case "sync": result = await self.store.entitlements()
            default: result = ["error": "unknown_action"]
            }
            self.reply(id, result)
        }
    }

    private func reply(_ id: String, _ payload: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.__tcIapReply('\(id)', \(json));", completionHandler: nil)
    }
}
