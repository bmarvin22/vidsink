import Foundation
import Observation

/// One store for every setting. Writes go straight to UserDefaults; there is no Apply button.
@MainActor
@Observable
final class SettingsStore {
    @ObservationIgnored private let defaults: UserDefaults

    var launchAtLogin: Bool { didSet { save(.launchAtLogin, launchAtLogin) } }
    var menuBarIcon: Bool { didSet { save(.menuBarIcon, menuBarIcon) } }
    var dropPanel: Bool { didSet { save(.dropPanel, dropPanel) } }
    var menuBarOnly: Bool { didSet { save(.menuBarOnly, menuBarOnly) } }
    var notifications: Bool { didSet { save(.notifications, notifications) } }
    var sounds: Bool { didSet { save(.sounds, sounds) } }
    var dockBadge: Bool { didSet { save(.dockBadge, dockBadge) } }
    var autoResume: Bool { didSet { save(.autoResume, autoResume) } }
    var autoDownloadOnPaste: Bool { didSet { save(.autoDownloadOnPaste, autoDownloadOnPaste) } }
    var appearance: AppearanceMode { didSet { save(.appearance, appearance.rawValue) } }

    var outputFolder: String { didSet { save(.outputFolder, outputFolder) } }
    var filenameTemplate: String { didSet { save(.filenameTemplate, filenameTemplate) } }
    var playlistSubfolder: Bool { didSet { save(.playlistSubfolder, playlistSubfolder) } }
    var numberPlaylistFiles: Bool { didSet { save(.playlistNumber, numberPlaylistFiles) } }
    var confirmDestination: Bool { didSet { save(.confirmDestination, confirmDestination) } }
    var duplicatePolicy: DuplicatePolicy { didSet { save(.duplicatePolicy, duplicatePolicy.rawValue) } }

    var postAction: PostAction { didSet { save(.postAction, postAction.rawValue) } }
    var hardwareEncode: Bool { didSet { save(.hardwareEncode, hardwareEncode) } }
    var embedThumbnail: Bool { didSet { save(.embedThumbnail, embedThumbnail) } }
    var embedMetadata: Bool { didSet { save(.embedMetadata, embedMetadata) } }
    var embedChapters: Bool { didSet { save(.embedChapters, embedChapters) } }
    var keepOriginal: Bool { didSet { save(.keepOriginal, keepOriginal) } }
    var scriptPath: String { didSet { save(.scriptPath, scriptPath) } }

    var subtitlesEnabled: Bool { didSet { save(.subtitlesEnabled, subtitlesEnabled) } }
    var subtitleLanguages: [String] { didSet { save(.subtitleLanguages, subtitleLanguages) } }
    var includeAutoCaptions: Bool { didSet { save(.includeAutoCaptions, includeAutoCaptions) } }
    var subtitleFormat: SubtitleFormat { didSet { save(.subtitleFormat, subtitleFormat.rawValue) } }
    var subtitleMode: SubtitleMode { didSet { save(.subtitleMode, subtitleMode.rawValue) } }
    var subtitlesOnly: Bool { didSet { save(.subtitlesOnly, subtitlesOnly) } }
    var audioFormat: AudioFormat { didSet { save(.audioFormat, audioFormat.rawValue) } }
    var audioBitrate: Int { didSet { save(.audioBitrate, audioBitrate) } }

    var cookieSource: CookieSource { didSet { save(.cookieSource, cookieSource.rawValue) } }
    var cookieFile: String { didSet { save(.cookieFile, cookieFile) } }

    var ytDlpPath: String { didSet { save(.ytDlpPath, ytDlpPath) } }
    var ffmpegPath: String { didSet { save(.ffmpegPath, ffmpegPath) } }
    var engineChannel: String { didSet { save(.engineChannel, engineChannel) } }
    var autoUpdateEngine: Bool { didSet { save(.autoUpdateEngine, autoUpdateEngine) } }
    var proxy: String { didSet { save(.proxy, proxy) } }
    var maxHeight: Int { didSet { save(.maxHeight, maxHeight) } }
    var preferCodec: CodecPreference { didSet { save(.preferCodec, preferCodec.rawValue) } }
    var preferHDR: Bool { didSet { save(.preferHDR, preferHDR) } }
    var playerClient: String { didSet { save(.playerClient, playerClient) } }

    var concurrency: Int { didSet { save(.concurrency, concurrency) } }
    var throttleKBps: Int { didSet { save(.throttleKBps, throttleKBps) } }
    var delaySeconds: Int { didSet { save(.delaySeconds, delaySeconds) } }
    var retries: Int { didSet { save(.retries, retries) } }
    var fragmentConcurrency: Int { didSet { save(.fragmentConcurrency, fragmentConcurrency) } }
    var chunkSize: String { didSet { save(.chunkSize, chunkSize) } }

    var customYtDlpArgs: String { didSet { save(.customYtDlpArgs, customYtDlpArgs) } }
    var customFfmpegArgs: String { didSet { save(.customFfmpegArgs, customFfmpegArgs) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        launchAtLogin = defaults.bool(forKey: SettingKey.launchAtLogin.rawValue)
        menuBarIcon = defaults.bool(forKey: SettingKey.menuBarIcon.rawValue)
        dropPanel = defaults.bool(forKey: SettingKey.dropPanel.rawValue)
        menuBarOnly = defaults.bool(forKey: SettingKey.menuBarOnly.rawValue)
        notifications = defaults.object(forKey: SettingKey.notifications.rawValue) as? Bool ?? true
        sounds = defaults.object(forKey: SettingKey.sounds.rawValue) as? Bool ?? true
        dockBadge = defaults.object(forKey: SettingKey.dockBadge.rawValue) as? Bool ?? true
        autoResume = defaults.object(forKey: SettingKey.autoResume.rawValue) as? Bool ?? true
        autoDownloadOnPaste = defaults.bool(forKey: SettingKey.autoDownloadOnPaste.rawValue)
        appearance = AppearanceMode(rawValue: defaults.string(forKey: SettingKey.appearance.rawValue) ?? "") ?? .system

        outputFolder = defaults.string(forKey: SettingKey.outputFolder.rawValue) ?? AppPaths.defaultDestination.path
        filenameTemplate = defaults.string(forKey: SettingKey.filenameTemplate.rawValue) ?? "%(title)s.%(ext)s"
        playlistSubfolder = defaults.object(forKey: SettingKey.playlistSubfolder.rawValue) as? Bool ?? true
        numberPlaylistFiles = defaults.object(forKey: SettingKey.playlistNumber.rawValue) as? Bool ?? true
        confirmDestination = defaults.bool(forKey: SettingKey.confirmDestination.rawValue)
        duplicatePolicy = DuplicatePolicy(rawValue: defaults.string(forKey: SettingKey.duplicatePolicy.rawValue) ?? "") ?? .ask

        postAction = PostAction(rawValue: defaults.string(forKey: SettingKey.postAction.rawValue) ?? "") ?? .remuxMP4
        hardwareEncode = defaults.object(forKey: SettingKey.hardwareEncode.rawValue) as? Bool ?? true
        embedThumbnail = defaults.object(forKey: SettingKey.embedThumbnail.rawValue) as? Bool ?? true
        embedMetadata = defaults.object(forKey: SettingKey.embedMetadata.rawValue) as? Bool ?? true
        embedChapters = defaults.bool(forKey: SettingKey.embedChapters.rawValue)
        keepOriginal = defaults.bool(forKey: SettingKey.keepOriginal.rawValue)
        scriptPath = defaults.string(forKey: SettingKey.scriptPath.rawValue) ?? ""

        subtitlesEnabled = defaults.object(forKey: SettingKey.subtitlesEnabled.rawValue) as? Bool ?? true
        subtitleLanguages = defaults.stringArray(forKey: SettingKey.subtitleLanguages.rawValue) ?? ["en"]
        includeAutoCaptions = defaults.object(forKey: SettingKey.includeAutoCaptions.rawValue) as? Bool ?? true
        subtitleFormat = SubtitleFormat(rawValue: defaults.string(forKey: SettingKey.subtitleFormat.rawValue) ?? "") ?? .srt
        subtitleMode = SubtitleMode(rawValue: defaults.string(forKey: SettingKey.subtitleMode.rawValue) ?? "") ?? .embed
        subtitlesOnly = defaults.bool(forKey: SettingKey.subtitlesOnly.rawValue)
        audioFormat = AudioFormat(rawValue: defaults.string(forKey: SettingKey.audioFormat.rawValue) ?? "") ?? .mp3
        audioBitrate = defaults.object(forKey: SettingKey.audioBitrate.rawValue) as? Int ?? 192

        cookieSource = CookieSource(rawValue: defaults.string(forKey: SettingKey.cookieSource.rawValue) ?? "") ?? .off
        cookieFile = defaults.string(forKey: SettingKey.cookieFile.rawValue) ?? ""

        ytDlpPath = defaults.string(forKey: SettingKey.ytDlpPath.rawValue) ?? ""
        ffmpegPath = defaults.string(forKey: SettingKey.ffmpegPath.rawValue) ?? ""
        engineChannel = defaults.string(forKey: SettingKey.engineChannel.rawValue) ?? "stable"
        autoUpdateEngine = defaults.object(forKey: SettingKey.autoUpdateEngine.rawValue) as? Bool ?? true
        proxy = defaults.string(forKey: SettingKey.proxy.rawValue) ?? ""
        maxHeight = defaults.object(forKey: SettingKey.maxHeight.rawValue) as? Int ?? 2160
        preferCodec = CodecPreference(rawValue: defaults.string(forKey: SettingKey.preferCodec.rawValue) ?? "") ?? .any
        preferHDR = defaults.object(forKey: SettingKey.preferHDR.rawValue) as? Bool ?? true
        playerClient = defaults.string(forKey: SettingKey.playerClient.rawValue) ?? "default"

        concurrency = min(6, max(1, defaults.object(forKey: SettingKey.concurrency.rawValue) as? Int ?? 2))
        throttleKBps = defaults.object(forKey: SettingKey.throttleKBps.rawValue) as? Int ?? 0
        delaySeconds = min(60, max(0, defaults.object(forKey: SettingKey.delaySeconds.rawValue) as? Int ?? 3))
        retries = defaults.object(forKey: SettingKey.retries.rawValue) as? Int ?? 3
        fragmentConcurrency = min(16, max(1, defaults.object(forKey: SettingKey.fragmentConcurrency.rawValue) as? Int ?? 1))
        chunkSize = defaults.string(forKey: SettingKey.chunkSize.rawValue) ?? ""

        customYtDlpArgs = defaults.string(forKey: SettingKey.customYtDlpArgs.rawValue) ?? ""
        customFfmpegArgs = defaults.string(forKey: SettingKey.customFfmpegArgs.rawValue) ?? ""

        applyGentleDefaultsIfNeeded()
    }

    /// YouTube slows a queue that opens many connections at once. Called once, so a store that
    /// already remembers "4 at once, 4 fragments, no pause" becomes gentle after the update.
    /// The user can raise every value again in Advanced settings.
    private func applyGentleDefaultsIfNeeded() {
        guard !defaults.bool(forKey: SettingKey.gentleDefaults.rawValue) else { return }
        concurrency = min(concurrency, 2)
        fragmentConcurrency = 1
        delaySeconds = max(delaySeconds, 3)
        defaults.set(true, forKey: SettingKey.gentleDefaults.rawValue)
    }

    private func save(_ key: SettingKey, _ value: Any) {
        defaults.set(value, forKey: key.rawValue)
    }

    var destinationURL: URL {
        let expanded = (outputFolder as NSString).expandingTildeInPath
        return URL(fileURLWithPath: expanded, isDirectory: true)
    }

    /// Extra argv for yt-dlp, split on spaces but never shell-interpolated.
    var parsedCustomArgs: [String] {
        customYtDlpArgs.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init)
    }
}
