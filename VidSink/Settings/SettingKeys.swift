import Foundation
import Observation

/// Typed settings keys. Every key is `vidsink.` prefixed (SPEC §8).
enum SettingKey: String, CaseIterable {
    // General
    case launchAtLogin = "vidsink.general.launchAtLogin"
    case menuBarIcon = "vidsink.general.menuBarIcon"
    case dropPanel = "vidsink.general.dropPanel"
    case menuBarOnly = "vidsink.general.menuBarOnly"
    case notifications = "vidsink.general.notifications"
    case sounds = "vidsink.general.sounds"
    case dockBadge = "vidsink.general.dockBadge"
    case autoResume = "vidsink.general.autoResume"
    case autoDownloadOnPaste = "vidsink.general.autoDownloadOnPaste"
    case appearance = "vidsink.general.appearance"

    // Output
    case outputFolder = "vidsink.output.folder"
    case filenameTemplate = "vidsink.output.filename"
    case playlistSubfolder = "vidsink.output.playlistSubfolder"
    case playlistNumber = "vidsink.output.playlistNumber"
    case confirmDestination = "vidsink.output.confirmDestination"
    case duplicatePolicy = "vidsink.output.duplicatePolicy"

    // Postprocessing
    case postAction = "vidsink.post.action"
    case hardwareEncode = "vidsink.post.hardwareEncode"
    case embedThumbnail = "vidsink.post.embedThumbnail"
    case embedMetadata = "vidsink.post.embedMetadata"
    case embedChapters = "vidsink.post.embedChapters"
    case keepOriginal = "vidsink.post.keepOriginal"
    case scriptPath = "vidsink.post.scriptPath"

    // Subtitles and audio
    case subtitlesEnabled = "vidsink.subs.enabled"
    case subtitleLanguages = "vidsink.subs.languages"
    case includeAutoCaptions = "vidsink.subs.includeAuto"
    case subtitleFormat = "vidsink.subs.format"
    case subtitleMode = "vidsink.subs.mode"
    case subtitlesOnly = "vidsink.subs.only"
    case audioFormat = "vidsink.audio.format"
    case audioBitrate = "vidsink.audio.bitrate"

    // Cookies and sites
    case cookieSource = "vidsink.cookies.source"
    case cookieFile = "vidsink.cookies.file"

    // Engine
    case ytDlpPath = "vidsink.engine.ytdlpPath"
    case engineChannel = "vidsink.engine.channel"
    case autoUpdateEngine = "vidsink.engine.autoUpdate"
    case ffmpegPath = "vidsink.engine.ffmpegPath"
    case proxy = "vidsink.engine.proxy"
    case maxHeight = "vidsink.engine.maxHeight"
    case preferCodec = "vidsink.engine.preferCodec"
    case preferHDR = "vidsink.engine.preferHDR"
    case playerClient = "vidsink.engine.playerClient"

    // Queue
    case concurrency = "vidsink.queue.concurrency"
    case throttleKBps = "vidsink.queue.throttleKBps"
    case delaySeconds = "vidsink.queue.delaySeconds"
    case retries = "vidsink.queue.retries"
    case fragmentConcurrency = "vidsink.queue.fragmentConcurrency"
    case gentleDefaults = "vidsink.queue.gentleDefaults"
    case chunkSize = "vidsink.queue.chunkSize"

    // Advanced
    case customYtDlpArgs = "vidsink.advanced.customYtDlpArgs"
    case customFfmpegArgs = "vidsink.advanced.customFfmpegArgs"
}
