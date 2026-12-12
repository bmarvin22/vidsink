import Foundation

// MARK: - A media candidate found on a page

struct SniffedMedia: Identifiable, Hashable, Sendable {
    enum Kind: String, Sendable, Hashable {
        case hls, dash, video, audio, image, link

        /// Quiet label used in the results rail.
        var label: String {
            switch self {
            case .hls: "HLS"
            case .dash: "DASH"
            case .video: "Video"
            case .audio: "Audio"
            case .image: "Image"
            case .link: "Link"
            }
        }

        var symbol: String {
            switch self {
            case .hls, .dash: "dot.radiowaves.left.and.right"
            case .video: "film"
            case .audio: "waveform"
            case .image: "photo"
            case .link: "link"
            }
        }

        var isMedia: Bool { self != .image && self != .link }
    }

    var id: String { url }
    var url: String
    var kind: Kind
    var pageURL: String
    var mime: String?
    var size: Int64?
    var source: String

    var host: String {
        URL(string: url)?.host()?.replacingOccurrences(of: "www.", with: "") ?? "page"
    }

    var pathLabel: String {
        guard let components = URL(string: url) else { return url }
        var path = components.path
        if path.isEmpty { path = "/" }
        if let query = components.query, !query.isEmpty {
            path += "?" + String(query.prefix(48))
        }
        return path
    }

    var isManifest: Bool { kind == .hls || kind == .dash }
}

// MARK: - The injected sniffer (SPEC §7.4)

enum MediaSniffer {
    static let handlerName = "vidsinkFound"

    /// Hooks fetch, XHR, performance entries, media tags, links, JSON-LD and og:video,
    /// then reports every media URL once.
    static let script = #"""
    (() => {
      if (window.__vidsinkInstalled) return;
      window.__vidsinkInstalled = true;
      const seen = new Set();
      const report = (url, kind, extra) => {
        if (!url || !/^https?:/i.test(url)) return;
        const key = url.split('#')[0];
        if (seen.has(key)) return;
        seen.add(key);
        try {
          const payload = Object.assign({ url: key, kind: kind, page: location.href, mime: '', size: 0, source: 'page' }, extra || {});
          window.webkit.messageHandlers.vidsinkFound.postMessage(payload);
        } catch (e) {}
      };
      const classify = (u) => {
        if (!u) return null;
        const path = String(u).split('?')[0].toLowerCase();
        if (/\.m3u8$/.test(path)) return 'hls';
        if (/\.mpd$/.test(path)) return 'dash';
        if (/\.(mp3|m4a|aac|flac|opus|ogg)$/.test(path)) return 'audio';
        if (/\.(mp4|webm|m4v|mov|mkv)$/.test(path)) return 'video';
        if (/\.(jpe?g|png|webp|gif|avif)$/.test(path)) return 'image';
        return null;
      };
      const originalFetch = window.fetch;
      if (originalFetch) {
        window.fetch = function () {
          try {
            const first = arguments[0];
            const url = typeof first === 'string' ? first : (first && first.url);
            const kind = classify(url);
            if (kind) report(url, kind, { source: 'fetch' });
          } catch (e) {}
          return originalFetch.apply(this, arguments);
        };
      }
      const originalOpen = XMLHttpRequest.prototype.open;
      XMLHttpRequest.prototype.open = function (method, url) {
        try {
          const kind = classify(url);
          if (kind) report(url, kind, { source: 'xhr' });
        } catch (e) {}
        return originalOpen.apply(this, arguments);
      };
      try {
        new PerformanceObserver((list) => {
          list.getEntries().forEach((entry) => {
            const kind = classify(entry.name);
            if (kind) report(entry.name, kind, { size: Math.round(entry.transferSize || 0), source: 'performance' });
          });
        }).observe({ entryTypes: ['resource'] });
      } catch (e) {}
      const scan = () => {
        try {
          document.querySelectorAll('video, audio').forEach((el) => {
            const current = el.currentSrc || el.src || '';
            const kind = classify(current);
            if (kind) report(current, kind, { source: 'tag' });
            el.querySelectorAll('source').forEach((source) => {
              const sourceKind = classify(source.src || '');
              if (sourceKind) report(source.src, sourceKind, { source: 'tag' });
            });
          });
        } catch (e) {}
        try {
          document.querySelectorAll('meta[property="og:video"], meta[property="og:video:url"], meta[property="og:video:secure_url"]').forEach((meta) => {
            const kind = classify(meta.content || '');
            if (kind) report(meta.content, kind, { source: 'meta' });
          });
        } catch (e) {}
        try {
          document.querySelectorAll('script[type="application/ld+json"]').forEach((script) => {
            try {
              const data = JSON.parse(script.textContent || '{}');
              (Array.isArray(data) ? data : [data]).forEach((item) => {
                if (!item) return;
                const candidate = item.contentUrl || item.embedUrl;
                const kind = classify(candidate || '');
                if (kind) report(candidate, kind, { source: 'jsonld' });
              });
            } catch (e) {}
          });
        } catch (e) {}
        try {
          document.querySelectorAll('a[href]').forEach((anchor) => {
            const kind = classify(anchor.href);
            if (kind && kind !== 'image') report(anchor.href, kind, { source: 'link' });
          });
        } catch (e) {}
      };
      try {
        new MutationObserver(scan).observe(document.documentElement, { childList: true, subtree: true });
      } catch (e) {}
      document.addEventListener('DOMContentLoaded', scan);
      document.addEventListener('play', (event) => {
        const target = event.target;
        const current = target && (target.currentSrc || target.src);
        const kind = classify(current || '');
        if (kind) report(current, kind, { source: 'play' });
      }, true);
      window.setInterval(scan, 2500);
    })();
    """#

    static func kind(fromRaw raw: String?) -> SniffedMedia.Kind? {
        switch raw {
        case "hls": return .hls
        case "dash": return .dash
        case "video": return .video
        case "audio": return .audio
        case "image": return .image
        case "link": return .link
        default: return nil
        }
    }

    static func kind(fromMime mime: String?) -> SniffedMedia.Kind? {
        guard let mime = mime?.lowercased() else { return nil }
        if mime.contains("mpegurl") { return .hls }
        if mime.contains("dash+xml") { return .dash }
        if mime.hasPrefix("video/") { return .video }
        if mime.hasPrefix("audio/") { return .audio }
        if mime.hasPrefix("image/") { return .image }
        return nil
    }
}
