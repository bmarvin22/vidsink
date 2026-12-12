import Foundation

// MARK: - yt-dlp -J payload, limited to the fields VidSink uses (SPEC §5.3)

struct MediaProbe: Codable, Sendable, Hashable {
    var id: String?
    var title: String?
    var description: String?
    var thumbnail: String?
    var thumbnails: [Thumbnail]?
    var duration: Double?
    var uploader: String?
    var channel: String?
    var viewCount: Int64?
    var webpageURL: String?
    var originalURL: String?
    var extractor: String?
    var extractorKey: String?
    /// The language the video was recorded in, as the site reports it (e.g. "en-US").
    var language: String?
    var isLive: Bool?
    var liveStatus: String?
    var wasLive: Bool?
    var chapters: [Chapter]?
    var subtitles: [String: [SubtitleTrack]]?
    var automaticCaptions: [String: [SubtitleTrack]]?
    var formats: [MediaFormat]?
    var entries: [PlaylistEntry]?
    var playlistCount: Int?
    var playlistTitle: String?

    enum CodingKeys: String, CodingKey {
        case id, title, description, thumbnail, thumbnails, duration, uploader, channel
        case viewCount = "view_count"
        case webpageURL = "webpage_url"
        case originalURL = "original_url"
        case extractor
        case language
        case extractorKey = "extractor_key"
        case isLive = "is_live"
        case liveStatus = "live_status"
        case wasLive = "was_live"
        case chapters
        case subtitles
        case automaticCaptions = "automatic_captions"
        case formats, entries
        case playlistCount = "playlist_count"
        case playlistTitle = "playlist_title"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        thumbnail = try c.decodeIfPresent(String.self, forKey: .thumbnail)
        thumbnails = try c.decodeIfPresent([Thumbnail].self, forKey: .thumbnails)
        duration = Self.lenientDouble(c, .duration)
        uploader = try c.decodeIfPresent(String.self, forKey: .uploader)
        channel = try c.decodeIfPresent(String.self, forKey: .channel)
        viewCount = try c.decodeIfPresent(Int64.self, forKey: .viewCount)
        webpageURL = try c.decodeIfPresent(String.self, forKey: .webpageURL)
        originalURL = try c.decodeIfPresent(String.self, forKey: .originalURL)
        extractor = try c.decodeIfPresent(String.self, forKey: .extractor)
        extractorKey = try c.decodeIfPresent(String.self, forKey: .extractorKey)
        language = try? c.decodeIfPresent(String.self, forKey: .language)
        isLive = try c.decodeIfPresent(Bool.self, forKey: .isLive)
        liveStatus = try c.decodeIfPresent(String.self, forKey: .liveStatus)
        wasLive = try c.decodeIfPresent(Bool.self, forKey: .wasLive)
        chapters = try c.decodeIfPresent([Chapter].self, forKey: .chapters)
        subtitles = try? c.decodeIfPresent([String: [SubtitleTrack]].self, forKey: .subtitles)
        automaticCaptions = try? c.decodeIfPresent([String: [SubtitleTrack]].self, forKey: .automaticCaptions)
        formats = try? c.decodeIfPresent([MediaFormat].self, forKey: .formats)
        entries = try? c.decodeIfPresent([PlaylistEntry].self, forKey: .entries)
        playlistCount = try c.decodeIfPresent(Int.self, forKey: .playlistCount)
        playlistTitle = try c.decodeIfPresent(String.self, forKey: .playlistTitle)
    }

    init() {}

    private static func lenientDouble(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Double? {
        if let d = try? c.decodeIfPresent(Double.self, forKey: key) { return d }
        if let s = try? c.decodeIfPresent(String.self, forKey: key) { return Double(s) }
        return nil
    }
}

struct Thumbnail: Codable, Sendable, Hashable {
    var url: String?
    var width: Int?
    var height: Int?
    var preference: Int?
}

struct Chapter: Codable, Sendable, Hashable, Identifiable {
    var startTime: Double?
    var endTime: Double?
    var title: String?
    var id: String { "\(startTime ?? 0)-\(title ?? "")" }

    enum CodingKeys: String, CodingKey {
        case startTime = "start_time"
        case endTime = "end_time"
        case title
    }
}

struct SubtitleTrack: Codable, Sendable, Hashable {
    var ext: String?
    var url: String?
    var name: String?
}

struct PlaylistEntry: Codable, Sendable, Hashable, Identifiable {
    var id: String
    var title: String?
    var duration: Double?
    var url: String?
    var index: Int?
    var thumbnails: [Thumbnail]?

    /// The largest picture the site offered for this entry, when a flat listing carries one.
    var bestThumbnailURL: URL? {
        let candidates = (thumbnails ?? []).compactMap { $0.url.flatMap(URL.init(string:)) }
        return candidates.max { $0.absoluteString.count < $1.absoluteString.count }
    }
}

struct MediaFormat: Codable, Sendable, Hashable, Identifiable {
    var formatId: String
    var ext: String?
    var height: Int?
    var width: Int?
    var fps: Double?
    var vcodec: String?
    var acodec: String?
    var tbr: Double?
    var vbr: Double?
    var abr: Double?
    var filesize: Int64?
    var filesizeApprox: Int64?
    var dynamicRange: String?
    var language: String?
    /// 10 is the language the video is about (its recording), -1 unknown, -10 a description track.
    var languagePreference: Int?
    var protocolName: String?
    var resolution: String?
    var audioChannels: Int?
    var hasDRM: Bool?
    /// The site's own name for the rendition, e.g. "2160p" for a 3840×1620 file.
    var formatNote: String?

    var id: String { formatId }

    enum CodingKeys: String, CodingKey {
        case formatId = "format_id"
        case ext, height, width, fps, vcodec, acodec, tbr, vbr, abr, filesize
        case filesizeApprox = "filesize_approx"
        case dynamicRange = "dynamic_range"
        case language
        case languagePreference = "language_preference"
        case protocolName = "protocol"
        case resolution
        case audioChannels = "audio_channels"
        case hasDRM = "has_drm"
        case formatNote = "format_note"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        formatId = (try? c.decode(String.self, forKey: .formatId)) ?? UUID().uuidString
        ext = try? c.decodeIfPresent(String.self, forKey: .ext)
        height = try? c.decodeIfPresent(Int.self, forKey: .height)
        width = try? c.decodeIfPresent(Int.self, forKey: .width)
        fps = try? c.decodeIfPresent(Double.self, forKey: .fps)
        vcodec = try? c.decodeIfPresent(String.self, forKey: .vcodec)
        acodec = try? c.decodeIfPresent(String.self, forKey: .acodec)
        tbr = try? c.decodeIfPresent(Double.self, forKey: .tbr)
        vbr = try? c.decodeIfPresent(Double.self, forKey: .vbr)
        abr = try? c.decodeIfPresent(Double.self, forKey: .abr)
        filesize = try? c.decodeIfPresent(Int64.self, forKey: .filesize)
        filesizeApprox = try? c.decodeIfPresent(Int64.self, forKey: .filesizeApprox)
        dynamicRange = try? c.decodeIfPresent(String.self, forKey: .dynamicRange)
        language = try? c.decodeIfPresent(String.self, forKey: .language)
        languagePreference = try? c.decodeIfPresent(Int.self, forKey: .languagePreference)
        protocolName = try? c.decodeIfPresent(String.self, forKey: .protocolName)
        resolution = try? c.decodeIfPresent(String.self, forKey: .resolution)
        audioChannels = try? c.decodeIfPresent(Int.self, forKey: .audioChannels)
        hasDRM = try? c.decodeIfPresent(Bool.self, forKey: .hasDRM)
        formatNote = try? c.decodeIfPresent(String.self, forKey: .formatNote)
    }

    init(formatId: String, ext: String? = nil, height: Int? = nil, width: Int? = nil,
         fps: Double? = nil, vcodec: String? = nil, acodec: String? = nil, tbr: Double? = nil,
         vbr: Double? = nil, abr: Double? = nil, filesize: Int64? = nil,
         filesizeApprox: Int64? = nil, dynamicRange: String? = nil, language: String? = nil,
         protocolName: String? = nil, resolution: String? = nil, audioChannels: Int? = nil,
         hasDRM: Bool? = nil) {
        self.formatId = formatId
        self.ext = ext
        self.height = height
        self.width = width
        self.fps = fps
        self.vcodec = vcodec
        self.acodec = acodec
        self.tbr = tbr
        self.vbr = vbr
        self.abr = abr
        self.filesize = filesize
        self.filesizeApprox = filesizeApprox
        self.dynamicRange = dynamicRange
        self.language = language
        self.protocolName = protocolName
        self.resolution = resolution
        self.audioChannels = audioChannels
        self.hasDRM = hasDRM
    }

    /// A multi-language video lists one track per language. The recorded one carries
    /// `language_preference` 10, and its note says "original" and "default". Either sign is enough.
    var isOriginalAudioTrack: Bool {
        if let preference = languagePreference, preference >= 10 { return true }
        return (formatNote ?? "").lowercased().contains("original")
    }

    /// A track that describes the picture for blind listeners. It is never the sound of the video.
    var isDescriptiveAudio: Bool { (languagePreference ?? 0) <= -10 }

    var isVideo: Bool { (vcodec ?? "none") != "none" }
    var isAudioOnly: Bool { !isVideo && (acodec ?? "none") != "none" }
    var isHDR: Bool {
        guard let range = dynamicRange?.uppercased() else { return false }
        return range != "SDR" && range != "NONE"
    }
    var bytes: Int64? { filesize ?? filesizeApprox }
}

// MARK: - Display helpers

extension MediaProbe {
    var bestThumbnailURL: URL? {
        let candidates = (thumbnails ?? []).compactMap { $0.url.flatMap(URL.init(string:)) }
        if let best = candidates.max(by: { ($0.absoluteString.count) < ($1.absoluteString.count) }) { return best }
        return thumbnail.flatMap(URL.init(string:))
    }

    var displayTitle: String {
        let value = (title ?? playlistTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? "Untitled" : value
    }

    var siteLabel: String {
        if let host = webpageURL.flatMap(URL.init(string:))?.host() {
            return host.replacingOccurrences(of: "www.", with: "")
        }
        return extractor ?? "Link"
    }

    var isLiveStream: Bool { isLive == true || liveStatus == "is_live" }

    var isPlaylist: Bool { (entries?.count ?? 0) > 0 || playlistCount != nil }

    var videoFormats: [MediaFormat] {
        (formats ?? []).filter { $0.isVideo && $0.hasDRM != true }
    }

    var audioFormats: [MediaFormat] {
        (formats ?? []).filter { $0.isAudioOnly && $0.hasDRM != true }
    }

    var availableHeights: [Int] {
        Array(Set(videoFormats.compactMap(\.height))).sorted(by: >)
    }

    var hasHDR: Bool { videoFormats.contains { $0.isHDR } }
    var maxFPS: Double? { videoFormats.compactMap(\.fps).max() }

    var subtitleLanguages: [String] {
        Array(Set((subtitles ?? [:]).keys)).sorted()
    }
    var autoCaptionLanguages: [String] {
        Array(Set((automaticCaptions ?? [:]).keys)).sorted()
    }
}

extension Double {
    /// "12:34" or "1:02:03". One format everywhere.
    var durationClock: String {
        let total = Int(rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, seconds) }
        return String(format: "%d:%02d", minutes, seconds)
    }
}

extension Int64 {
    /// "1.2 GB" with one decimal above 100 MB.
    var byteSizeLabel: String {
        ByteCountFormatter.string(fromByteCount: self, countStyle: .file)
    }
}

extension Int64 {
    var byteSpeedLabel: String {
        let value = ByteCountFormatter.string(fromByteCount: self, countStyle: .file)
        return "\(value)/s"
    }
}
