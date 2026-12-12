import Foundation

/// Filename template expansion (SPEC Appendix E).
enum FilenameTemplate {
    static let tokens: [(token: String, description: String)] = [
        ("%(title)s", "Video title"),
        ("%(id)s", "Site id"),
        ("%(ext)s", "File extension"),
        ("%(resolution)s", "3840x2160"),
        ("%(height)s", "2160"),
        ("%(fps)s", "Frames per second"),
        ("%(duration_string)s", "H:MM:SS"),
        ("%(upload_date)s", "YYYYMMDD"),
        ("%(channel)s", "Channel"),
        ("%(uploader)s", "Uploader"),
        ("%(extractor)s", "Site name"),
        ("%(playlist_title)s", "Playlist title"),
        ("%(playlist_index)s", "Number in the playlist"),
        ("%(download_id)s", "VidSink id"),
        ("%(epoch)s", "Unix time")
    ]

    /// Expands the tokens VidSink knows about. Unknown tokens are left for yt-dlp to fill.
    static func expand(_ template: String,
                       title: String,
                       id: String? = nil,
                       ext: String? = nil,
                       height: Int? = nil,
                       fps: Double? = nil,
                       duration: Double? = nil,
                       uploader: String? = nil,
                       extractor: String? = nil,
                       playlistTitle: String? = nil,
                       playlistIndex: Int? = nil,
                       downloadId: String? = nil,
                       date: Date = Date()) -> String {
        var output = template
        let vertical = height.map { "\($0)" } ?? ""
        let resolution = height.map { "\(($0 * 16) / 9)x\($0)" } ?? ""
        let values: [String: String] = [
            "%(title)s": title,
            "%(id)s": id ?? "",
            "%(ext)s": ext ?? "",
            "%(resolution)s": resolution,
            "%(height)s": vertical,
            "%(fps)s": fps.map { String(Int($0)) } ?? "",
            "%(duration_string)s": duration.map(\.durationClock) ?? "",
            "%(upload_date)s": date.formatted(.dateTime.year().month().day()),
            "%(channel)s": uploader ?? "",
            "%(uploader)s": uploader ?? "",
            "%(extractor)s": extractor ?? "",
            "%(playlist_title)s": playlistTitle ?? "",
            "%(playlist_index)s": playlistIndex.map(String.init) ?? "",
            "%(download_id)s": downloadId ?? "",
            "%(epoch)s": String(Int(date.timeIntervalSince1970))
        ]
        for (token, value) in values {
            output = output.replacingOccurrences(of: token, with: value)
        }
        return output
    }

    // MARK: - Playlist numbering

    /// Two digits, and more when the list is longer: 05, 42, 107.
    static func playlistWidth(largestNumber: Int) -> Int {
        max(2, String(max(0, largestNumber)).count)
    }

    /// "03 - " in front of a name, so a playlist folder sorts in online order.
    static func playlistPrefix(index: Int, width: Int) -> String {
        String(format: "%0\(max(2, width))d - ", max(0, index))
    }

    /// The width that fits every number in a range such as "1-4,9-12".
    static func playlistWidth(range: String) -> Int {
        let numbers = range.components(separatedBy: CharacterSet.decimalDigits.inverted)
            .compactMap { Int($0) }
        return playlistWidth(largestNumber: numbers.max() ?? 0)
    }

    /// yt-dlp fills this one itself, on a playlist download in a single run.
    static func playlistIndexToken(range: String) -> String {
        "%(playlist_index)0\(playlistWidth(range: range))d - "
    }

    /// Strips characters macOS dislikes, collapses whitespace, clamps to 240 bytes.
    static func sanitize(_ name: String) -> String {
        var cleaned = name
        let illegal = CharacterSet(charactersIn: "/\\:\u{0}")
            .union(.controlCharacters)
        cleaned = cleaned.components(separatedBy: illegal).joined(separator: "-")
        cleaned = cleaned.replacingOccurrences(of: "  ", with: " ")
        cleaned = cleaned.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        if cleaned.utf8.count > 240 {
            let suffix = "-" + String(abs(cleaned.hashValue)).prefix(8)
            var trimmed = cleaned
            while trimmed.utf8.count + suffix.count > 240, !trimmed.isEmpty { trimmed.removeLast() }
            cleaned = trimmed + suffix
        }
        return cleaned.isEmpty ? "Untitled" : cleaned
    }

    /// A readable name for the confirm sheet and for the library.
    static func preview(_ template: String, for probe: MediaProbe?) -> String {
        guard let probe else { return sanitize(template.replacingOccurrences(of: "%(ext)s", with: "mp4")) }
        let height = probe.availableHeights.first
        let name = expand(template,
                          title: probe.displayTitle,
                          id: probe.id,
                          ext: probe.videoFormats.first?.ext ?? "mp4",
                          height: height,
                          fps: probe.maxFPS,
                          duration: probe.duration,
                          uploader: probe.uploader ?? probe.channel,
                          extractor: probe.extractor,
                          playlistTitle: probe.playlistTitle,
                          downloadId: "ab12cd34")
        return sanitize(name)
    }
}
