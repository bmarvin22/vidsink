import SwiftUI
import WebKit
import Observation

// MARK: - Browser controller

/// Owns one WKWebView with a persistent profile, so site logins survive between runs.
@MainActor
@Observable
final class BrowserController {
    let webView: WKWebView
    let contentController: WKUserContentController
    let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    var addressText = ""
    var canGoBack = false
    var canGoForward = false
    var isLoading = false
    var progress: Double = 0
    var pageTitle = ""
    var results: [SniffedMedia] = []
    var selectedURLs: Set<String> = []

    private let bridge = SniffBridge()
    private var observations: [NSKeyValueObservation] = []
    private var hasStarted = false

    init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        contentController = configuration.userContentController

        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        webView.customUserAgent = userAgent
        webView.allowsMagnification = true

        bridge.owner = self
        contentController.add(bridge, name: MediaSniffer.handlerName)
        contentController.addUserScript(
            WKUserScript(source: MediaSniffer.script,
                         injectionTime: .atDocumentStart,
                         forMainFrameOnly: false)
        )
        webView.navigationDelegate = bridge

        observe()
    }

    // MARK: Navigation

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        load("https://duckduckgo.com")
    }

    func load(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var candidate = trimmed
        if !trimmed.lowercased().hasPrefix("http") {
            if trimmed.contains(".") && !trimmed.contains(" ") {
                candidate = "https://" + trimmed
            } else {
                let query = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
                candidate = "https://duckduckgo.com/?q=" + query
            }
        }
        guard let url = URL(string: candidate) else { return }
        webView.load(URLRequest(url: url))
    }

    func goBack() {
        guard webView.canGoBack else { return }
        webView.goBack()
    }

    func goForward() {
        guard webView.canGoForward else { return }
        webView.goForward()
    }

    func reload() {
        if webView.isLoading { webView.stopLoading() } else { webView.reload() }
    }

    func openInSafari() {
        guard let url = webView.url else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: Results

    func ingest(_ media: SniffedMedia) {
        guard !results.contains(where: { $0.url == media.url }) else { return }
        results.append(media)
        results.sort { lhs, rhs in
            if lhs.kind == rhs.kind { return lhs.url < rhs.url }
            return lhs.kind.label < rhs.kind.label
        }
    }

    func toggleSelection(_ media: SniffedMedia) {
        if selectedURLs.contains(media.url) {
            selectedURLs.remove(media.url)
        } else {
            selectedURLs.insert(media.url)
        }
    }

    func selectAll(in list: [SniffedMedia]) {
        let allSelected = list.allSatisfy { selectedURLs.contains($0.url) }
        for media in list {
            if allSelected { selectedURLs.remove(media.url) } else { selectedURLs.insert(media.url) }
        }
    }

    var selectedMedia: [SniffedMedia] {
        results.filter { selectedURLs.contains($0.url) }
    }

    // MARK: Cookies

    /// Returns a Netscape-free cookie header for yt-dlp hand-off, or nil when there is nothing.
    func cookieHeader(for url: String) async -> String? {
        let cookies = await webView.configuration.websiteDataStore.httpCookieStore.allCookies()
        guard !cookies.isEmpty else { return nil }
        let host = self.webView.url?.host()
        let relevant = cookies.filter { cookie in
            guard let host else { return true }
            return host.hasSuffix(cookie.domain.hasPrefix(".") ? String(cookie.domain.dropFirst()) : cookie.domain)
                || cookie.domain.hasSuffix(host)
        }
        guard !relevant.isEmpty else { return nil }
        return relevant.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
    }

    // MARK: Observation

    private func observe() {
        observations.append(webView.observe(\.canGoBack, options: [.new]) { [weak self] webView, _ in
            let value = webView.canGoBack
            Task { @MainActor in self?.canGoBack = value }
        })
        observations.append(webView.observe(\.canGoForward, options: [.new]) { [weak self] webView, _ in
            let value = webView.canGoForward
            Task { @MainActor in self?.canGoForward = value }
        })
        observations.append(webView.observe(\.isLoading, options: [.new]) { [weak self] webView, _ in
            let value = webView.isLoading
            Task { @MainActor in self?.isLoading = value }
        })
        observations.append(webView.observe(\.estimatedProgress, options: [.new]) { [weak self] webView, _ in
            let value = webView.estimatedProgress
            Task { @MainActor in self?.progress = value }
        })
        observations.append(webView.observe(\.url, options: [.new]) { [weak self] webView, _ in
            let text = webView.url?.absoluteString ?? ""
            Task { @MainActor in
                guard let self, !text.isEmpty else { return }
                self.addressText = text
            }
        })
        observations.append(webView.observe(\.title, options: [.new]) { [weak self] webView, _ in
            let value = webView.title ?? ""
            Task { @MainActor in self?.pageTitle = value }
        })
    }
}

// MARK: - Bridge

/// Script message handler plus navigation delegate. Hops to the main actor for state.
final class SniffBridge: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    weak var owner: BrowserController?

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard message.name == MediaSniffer.handlerName,
              let body = message.body as? [String: Any],
              let url = body["url"] as? String
        else { return }
        let kind = MediaSniffer.kind(fromRaw: body["kind"] as? String)
            ?? MediaSniffer.kind(fromMime: body["mime"] as? String)
        guard let kind else { return }
        let reportedSite = body["page"] as? String ?? ""
        let mime = body["mime"] as? String
        let source = body["source"] as? String ?? "page"
        let size = (body["size"] as? NSNumber)?.int64Value
        Task { @MainActor [weak self] in
            guard let owner = self?.owner else { return }
            let site = reportedSite.isEmpty ? (owner.webView.url?.absoluteString ?? "") : reportedSite
            owner.ingest(SniffedMedia(url: url,
                                     kind: kind,
                                     pageURL: site,
                                     mime: mime,
                                     size: size,
                                     source: source))
        }
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if let response = navigationResponse.response as? HTTPURLResponse,
           let url = response.url?.absoluteString,
           let kind = MediaSniffer.kind(fromMime: response.mimeType) {
            let length = response.expectedContentLength > 0 ? Int64(response.expectedContentLength) : nil
            let media = SniffedMedia(url: url,
                                     kind: kind,
                                     pageURL: webView.url?.absoluteString ?? "",
                                     mime: response.mimeType,
                                     size: length,
                                     source: "response")
            Task { @MainActor [weak self] in
                self?.owner?.ingest(media)
            }
            // Do not replace the page with a raw media file.
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }
}

// MARK: - SwiftUI wrapper

struct WebViewContainer: NSViewRepresentable {
    let controller: BrowserController

    func makeNSView(context: Context) -> WKWebView {
        controller.webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) { }
}
