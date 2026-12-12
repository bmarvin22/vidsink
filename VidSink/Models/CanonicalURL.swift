import Foundation
import CryptoKit

/// Normalizes a URL for duplicate detection (SPEC §7.2).
enum CanonicalURL {
    private static let trackingKeys: Set<String> = [
        "utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content",
        "fbclid", "gclid", "si", "feature", "t", "igshid", "mc_cid", "mc_eid"
    ]

    static func normalize(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed) else { return trimmed.lowercased() }
        components.fragment = nil
        components.scheme = components.scheme?.lowercased()
        if var host = components.host?.lowercased() {
            if host.hasPrefix("www.") { host.removeFirst(4) }
            if host == "m.youtube.com" { host = "youtube.com" }
            components.host = host
        }

        // youtu.be/<id> and youtube.com/watch?v=<id> describe the same video.
        if components.host == "youtu.be", let id = components.path.split(separator: "/").first, !id.isEmpty {
            components.host = "youtube.com"
            components.path = "/watch"
            components.queryItems = [URLQueryItem(name: "v", value: String(id))]
        }

        if let items = components.queryItems {
            let kept = items
                .filter { !trackingKeys.contains($0.name.lowercased()) }
                .sorted { $0.name < $1.name }
            components.queryItems = kept.isEmpty ? nil : kept
        }

        var string = components.string ?? trimmed
        if string.hasSuffix("?") { string.removeLast() }
        if string.hasSuffix("/"), components.path != "/" { string.removeLast() }
        return string
    }

    /// Domain without "www.", for quiet labels.
    static func host(_ raw: String) -> String? {
        URL(string: raw)?.host()?.replacingOccurrences(of: "www.", with: "")
    }

    /// True when the string looks like an http(s) link.
    static func isWebURL(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() else { return false }
        return (scheme == "http" || scheme == "https") && (url.host()?.contains(".") ?? false)
    }

    /// Pulls http(s) URLs out of pasted text, one per line.
    static func extractURLs(from text: String) -> [String] {
        text.split(whereSeparator: { $0 == "\n" || $0 == "\r" || $0 == " " || $0 == "\t" })
            .map(String.init)
            .filter(isWebURL)
    }

    /// Stable cache key for a probe.
    static func cacheKey(_ raw: String) -> String {
        let digest = SHA256.hash(data: Data(normalize(raw).utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
