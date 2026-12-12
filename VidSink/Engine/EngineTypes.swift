import Foundation

// MARK: - Binaries

struct Binaries: Sendable, Hashable {
    var ytDlp: URL
    var ffmpeg: URL?
    var ffprobe: URL?
    var deno: URL?
}

// MARK: - Probe request

struct ProbeRequest: Sendable {
    var url: String
    var cookiesFile: URL?
    var cookiesFromBrowser: String?
    var proxy: String?
    var extractorArgs: String?
    var playerClient: String?
    var jsRuntime: URL?
    var timeout: TimeInterval = 25
    var flatPlaylist: Bool = false
    var binaries: Binaries
}

// MARK: - Download plan

struct DownloadPlan: Sendable, Identifiable {
    var id: UUID
    var itemID: UUID
    var url: String
    var title: String
    var selection: String
    var destinationFolder: URL
    var filenameTemplate: String
    var tempDirectory: URL
    var container: VideoContainer
    var postAction: PostAction
    var hardwareEncode: Bool = true
    var audioFormat: AudioFormat
    var audioBitrate: Int
    var subtitleLangs: [String]
    var embedSubtitles: Bool
    var subtitleFormat: SubtitleFormat
    var subtitlesOnly: Bool
    var includeAutoCaptions: Bool
    var embedThumbnail: Bool
    var embedMetadata: Bool
    var embedChapters: Bool
    var sponsorBlock: [String]
    var trimStart: String?
    var trimEnd: String?
    var keyframeAccurate: Bool
    var headers: [String: String]
    var cookiesFile: URL?
    var cookiesFromBrowser: String?
    var proxy: String?
    var rateLimitBps: Int64?
    var fragmentConcurrency: Int
    var retries: Int
    var extractorArgs: String?
    var playerClient: String?
    var jsRuntime: URL?
    var customArgs: [String] = []
    var isLive: Bool
    var playlistItems: String?
    var playlistSubfolder: Bool
    /// Off when the person wants plain names: no "07 - " in front of a playlist file.
    var numberPlaylistFiles: Bool
    var binaries: Binaries

    init(item: DownloadItem,
         selection: String,
         tempDirectory: URL,
         binaries: Binaries,
         numberPlaylistFiles: Bool = true) {
        id = UUID()
        itemID = item.id
        url = item.url
        title = item.title
        self.selection = selection
        destinationFolder = URL(fileURLWithPath: item.destinationFolder ?? AppPaths.defaultDestination.path)
        // A playlist entry keeps its place in the name, so the folder sorts in online order.
        let baseTemplate = item.filenameTemplate ?? "%(title)s.%(ext)s"
        self.numberPlaylistFiles = numberPlaylistFiles
        if numberPlaylistFiles, let index = item.playlistIndex {
            let width = item.playlistNumberWidth ?? FilenameTemplate.playlistWidth(largestNumber: index)
            filenameTemplate = FilenameTemplate.playlistPrefix(index: index, width: width) + baseTemplate
        } else {
            filenameTemplate = baseTemplate
        }
        self.tempDirectory = tempDirectory
        container = item.preset.container
        audioFormat = item.preset.audioFormat
        audioBitrate = item.preset.audioBitrate
        subtitleLangs = item.preset.subtitleLanguages
        embedSubtitles = item.preset.embedSubtitles
        subtitleFormat = item.preset.subtitleFormat
        subtitlesOnly = item.preset.subtitlesOnly
        includeAutoCaptions = true
        embedThumbnail = item.preset.embedThumbnail
        embedMetadata = item.preset.embedMetadata
        embedChapters = item.preset.embedChapters
        sponsorBlock = item.preset.sponsorBlock
        trimStart = item.preset.trimRange?.start
        trimEnd = item.preset.trimRange?.end
        keyframeAccurate = true
        headers = item.headers
        cookiesFile = item.cookiesFile.map { URL(fileURLWithPath: $0) }
        proxy = nil
        rateLimitBps = nil
        fragmentConcurrency = 4
        retries = 3
        isLive = item.isLive
        playlistItems = item.preset.playlistItems.isEmpty ? nil : item.preset.playlistItems
        playlistSubfolder = item.preset.playlistSubfolder
        self.binaries = binaries
        // Audio-only items use the audio post action; container stays mp4 for merging.
        if item.preset.audioOnly {
            postAction = .audioOnly
        } else {
            postAction = .remuxMP4
        }
    }
}

// MARK: - Progress + events

struct DownloadProgress: Sendable, Equatable {
    var bytesDownloaded: Int64
    var bytesTotal: Int64?
    var speedBps: Double
    var etaSeconds: Double?
    var fragmentIndex: Int?
    var fragmentCount: Int?
    var filename: String?
}

struct EngineFailure: Sendable, Error, Equatable {
    var code: EngineErrorCode
    var message: String
    var detail: String?
}

enum EngineEvent: Sendable {
    case started
    case progress(DownloadProgress)
    case phase(DownloadPhase)
    case note(String)
    case outputFile(String)
    case finished
    case failed(EngineFailure)
}

// MARK: - Engine surface used by the queue

protocol DownloadEngineProtocol: Sendable {
    func probe(_ request: ProbeRequest) async throws -> MediaProbe
    func start(_ plan: DownloadPlan) -> AsyncStream<EngineEvent>
    func updateBinaries(_ binaries: Binaries) async
    func pause(itemID: UUID)
    func resume(itemID: UUID)
    func cancel(itemID: UUID)
    func cancelAll()
}

// MARK: - Paths

enum AppPaths {
    static let appSupport: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("VidSink", isDirectory: true)
    }()

    static let caches: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("VidSink", isDirectory: true)
    }()

    static var temp: URL { caches.appendingPathComponent("Temp", isDirectory: true) }
    static var thumbs: URL { caches.appendingPathComponent("Thumbs", isDirectory: true) }
    static var probeCache: URL { caches.appendingPathComponent("probe-cache", isDirectory: true) }
    static var engine: URL { appSupport.appendingPathComponent("engine", isDirectory: true) }
    static var cookies: URL { appSupport.appendingPathComponent("cookies", isDirectory: true) }
    static var logs: URL {
        let base = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Logs/VidSink", isDirectory: true)
    }

    static var defaultDestination: URL {
        let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        return movies.appendingPathComponent("VidSink", isDirectory: true)
    }

    static var storeFile: URL { appSupport.appendingPathComponent("store.json") }

    static func prepareDirectories() {
        for url in [appSupport, caches, temp, thumbs, probeCache, engine, cookies, logs] {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }

    /// Free space on the volume that holds `url`, in bytes. Works before the folder exists.
    static func freeSpace(at url: URL) -> Int64? {
        var probe = url
        while !FileManager.default.fileExists(atPath: probe.path) {
            let parent = probe.deletingLastPathComponent()
            if parent.path == probe.path { break }
            probe = parent
        }
        let values = try? probe.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let value = values?.volumeAvailableCapacityForImportantUsage { return value }
        let attrs = try? FileManager.default.attributesOfFileSystem(forPath: probe.path)
        return (attrs?[.systemFreeSize] as? NSNumber)?.int64Value
    }
}
