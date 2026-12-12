import Foundation

// MARK: - Preset chosen on the main screen

struct DownloadPreset: Codable, Sendable, Hashable {
    var height: Int?
    var audioOnly: Bool = false
    var audioFormat: AudioFormat = .mp3
    var audioBitrate: Int = 192
    var container: VideoContainer = .mp4
    var preferHDR: Bool = true
    var codec: CodecPreference = .any
    var writeSubtitles: Bool = false
    var subtitleLanguages: [String] = []
    var embedSubtitles: Bool = true
    var subtitleFormat: SubtitleFormat = .srt
    var subtitlesOnly: Bool = false
    var embedThumbnail: Bool = true
    var embedMetadata: Bool = true
    var embedChapters: Bool = false
    var sponsorBlock: [String] = []
    var trimStart: String = ""
    var trimEnd: String = ""
    var playlistItems: String = ""
    var playlistSubfolder: Bool = true

    var trimRange: (start: String, end: String)? {
        let start = trimStart.trimmingCharacters(in: .whitespaces)
        let end = trimEnd.trimmingCharacters(in: .whitespaces)
        guard !start.isEmpty || !end.isEmpty else { return nil }
        return (start.isEmpty ? "0:00" : start, end.isEmpty ? "99:59:59" : end)
    }
}

// MARK: - Queue item (SPEC §5.1)

struct DownloadItem: Identifiable, Codable, Sendable, Hashable {
    var id: UUID = UUID()
    var url: String
    var canonicalURL: String
    var title: String
    var uploader: String?
    var extractor: String?
    var thumbnailURL: String?
    var duration: Double?
    var state: DownloadState = .queued
    var priority: Int = 1
    var formatSelection: String?
    var qualityLabel: String = "Best"
    var preset: DownloadPreset = DownloadPreset()
    var destinationFolder: String?
    var filenameTemplate: String?
    var bytesDownloaded: Int64 = 0
    var bytesTotal: Int64?
    var speedBps: Double = 0
    var etaSeconds: Double?
    var progress: Double = 0
    var phase: DownloadPhase = .none
    var errorCode: EngineErrorCode?
    var errorMessage: String?
    var errorLog: String?
    var createdAt: Date = Date()
    var startedAt: Date?
    var finishedAt: Date?
    var outputPath: String?
    var playlistTitle: String?
    var playlistIndex: Int?
    /// Digits for the number in front of the file name: 2 for 40 videos, 3 for 120.
    var playlistNumberWidth: Int?
    var downloadId: String = DownloadItem.makeDownloadId()
    var retryCount: Int = 0
    var isLive: Bool = false
    var headers: [String: String] = [:]
    var cookiesFile: String?
    var sizeHint: Int64?
    /// Set when captions were refused for this file, so the retry skips them.
    var skipSubtitles: Bool?

    static func makeDownloadId() -> String {
        String(UUID().uuidString.prefix(8)).lowercased()
    }

    var domain: String {
        if let host = URL(string: url)?.host() { return host.replacingOccurrences(of: "www.", with: "") }
        return extractor ?? "link"
    }

    var isAudio: Bool { preset.audioOnly }

    /// Remaining bytes, when a total is known.
    var remainingBytes: Int64? {
        guard let total = bytesTotal else { return nil }
        return max(0, total - bytesDownloaded)
    }

    /// The end of a stream with no speed. yt-dlp is waiting on the site, not downloading.
    /// It sends nothing while it retries, so the row would otherwise say 100% and Zero KB.
    var isWaitingForSite: Bool {
        guard state == .downloading, speedBps <= 0 else { return false }
        return progress >= 0.999 || remainingBytes == 0
    }

    /// Status line for the queue row. No trailing period, no hype.
    var statusLine: String {
        switch state {
        case .downloading:
            if isWaitingForSite { return "Waiting for the site" }
            var parts: [String] = []
            if speedBps > 0 { parts.append(Int64(speedBps).byteSpeedLabel) }
            if let eta = etaSeconds, eta > 0 { parts.append("\(Int(eta))s left") }
            if let remaining = remainingBytes { parts.append(remaining.byteSizeLabel) }
            return parts.joined(separator: " · ")
        case .paused: return "Paused"
        case .postprocessing: return "Converting with ffmpeg"
        case .moving: return "Moving into place"
        case .queued: return "Waiting for a slot"
        case .failed: return errorMessage ?? "Something went wrong"
        case .canceled: return "Canceled"
        case .completed:
            guard let finishedAt else { return "Done · just now" }
            let ago = Date().timeIntervalSince(finishedAt)
            let relative = ago < 90 ? "just now" : finishedAt.formatted(.relative(presentation: .named))
            return "Done · \(relative)"
        default: return state.title
        }
    }
}

extension Date {
    /// One short, readable relative time: "just now", "4 min ago", "yesterday".
    var compactRelative: String {
        let seconds = Date().timeIntervalSince(self)
        if seconds < 60 { return "just now" }
        if seconds < 3600 {
            let minutes = Int(seconds / 60)
            return minutes == 1 ? "1 min ago" : "\(minutes) min ago"
        }
        if seconds < 86_400 {
            let hours = Int(seconds / 3600)
            return hours == 1 ? "1 hour ago" : "\(hours) hours ago"
        }
        let days = Int(seconds / 86_400)
        if days == 1 { return "yesterday" }
        if days < 7 { return "\(days) days ago" }
        return formatted(.dateTime.day().month(.abbreviated))
    }
}

// MARK: - History (SPEC §5.2)

struct HistoryRecord: Identifiable, Codable, Sendable, Hashable {
    var id: UUID = UUID()
    var url: String
    var canonicalURL: String
    var title: String
    var extractor: String?
    var qualityLabel: String
    var bytes: Int64?
    var duration: Double?
    var status: DownloadState
    var errorMessage: String?
    var destinationPath: String?
    var startedAt: Date = Date()
    var finishedAt: Date = Date()
    var downloadId: String
    var isFavorite: Bool = false
    var playlistTitle: String?
    var thumbnailURL: String?
}

// MARK: - Library item

struct LibraryItem: Identifiable, Codable, Sendable, Hashable {
    var id: UUID = UUID()
    var path: String
    var title: String
    var url: String
    var sourceLabel: String
    var qualityLabel: String
    var bytes: Int64?
    var duration: Double?
    var thumbnailURL: String?
    var dateAdded: Date = Date()
    var isFavorite: Bool = false
    var isAudio: Bool

    var fileURL: URL { URL(fileURLWithPath: path) }
    var existsOnDisk: Bool { FileManager.default.fileExists(atPath: path) }
    var ext: String { fileURL.pathExtension.lowercased() }
}

// MARK: - Quality option

struct QualityOption: Identifiable, Hashable, Sendable {
    enum Kind: String, Sendable, Hashable {
        case best, video, audio
    }

    var id: String
    var kind: Kind
    var label: String
    var detail: String?
    var height: Int?
    var estimatedBytes: Int64?
    var formatSelection: String
    var badges: [String] = []
    var available: Bool = true
    /// Name to remember for the file, e.g. "2160p". Falls back to the label.
    var tierLabel: String?
}
