import Foundation
import SwiftUI
import AppKit
import Observation

enum ProbeState: Equatable {
    case idle
    case probing
    case ready
    case failed(String)
}

enum LibraryLayout: String, Sendable {
    case grid, list
}

/// What the settings row says about an engine update (SPEC §6.1).
enum EngineUpdateState: Equatable {
    case idle
    case working
    case current(String)
    case updated(String)
    case failed(String)
}

struct DuplicatePrompt: Identifiable {
    var id = UUID()
    var item: DownloadItem
    var existingPath: String
}

/// The single main-actor model behind every view.
@MainActor
@Observable
final class AppModel {
    // Services
    let settings: SettingsStore
    let engine: any DownloadEngineProtocol
    let scheduler: DownloadScheduler
    private let store = PersistedStore()
    private var saveTask: Task<Void, Never>?
    var probeTask: Task<Void, Never>?
    private var logBuffer: [UUID: [String]] = [:]
    var lastPasteboardChange = -1

    /// Set by the URL field so clipboard offers do not fight with typing.
    var isTextFieldFocused: Bool = false

    // Engine
    var binaries: Binaries
    var ytDlpVersion: String?
    var ffmpegVersion: String?
    var diskFree: Int64?
    var isBootstrapped = false
    var engineUpdate: EngineUpdateState = .idle

    // Navigation
    var section: SidebarSection = .downloads
    var libraryTab: LibraryTab = .library
    var showInspector = true
    var showOnboarding = false
    var showBrowser = false
    var showEngineLab = false

    // Main screen
    var urlText = ""
    var probe: MediaProbe?
    var probeState: ProbeState = .idle
    var qualityOptions: [QualityOption] = []
    var selectedQualityID: String?
    var preset = DownloadPreset()
    var clipboardSuggestion: String?
    var showSubtitleSheet = false
    var showPlaylistSheet = false
    var showPlaylistPicker = false
    var playlistSelection: Set<String> = []
    var playlistFolderName = ""
    var playlistAudioOnly = false
    var playlistMaxHeight: Int?
    var playlistAudioFormat: AudioFormat = .mp3
    var playlistAudioBitrate = 192
    /// The last playlist that opened its picker by itself, so a re-probe does not reopen it.
    var autoOpenedPlaylistURL: String?
    /// The batch the last playlist add created, so the toast can take it all back.
    var lastPlaylistBatch: PlaylistBatch?
    var showAdvancedSheet = false
    var showConfirmDestination = false
    var pendingDestinationItem: DownloadItem?
    var duplicatePrompt: DuplicatePrompt?
    var applyDuplicateChoiceToAll = false
    var toast: ToastMessage?
    var recentProbes: [MediaProbe] = []

    // Data
    var items: [DownloadItem] = []
    var library: [LibraryItem] = []
    var history: [HistoryRecord] = []

    // Library and queue UI state
    var libraryFilter: LibraryFilter = .all
    var librarySort: LibrarySort = .newest
    var librarySearch = ""
    var libraryLayout: LibraryLayout = .grid
    var selectedLibraryID: UUID?
    var historySearch = ""
    var queueSearch = ""
    var isPausedAll = false

    init(settings: SettingsStore, engine: any DownloadEngineProtocol, scheduler: DownloadScheduler, binaries: Binaries) {
        self.settings = settings
        self.engine = engine
        self.scheduler = scheduler
        self.binaries = binaries
        var preset = DownloadPreset()
        preset.container = .mp4
        preset.audioFormat = settings.audioFormat
        preset.audioBitrate = settings.audioBitrate
        preset.preferHDR = settings.preferHDR
        preset.codec = settings.preferCodec
        preset.writeSubtitles = settings.subtitlesEnabled
        preset.subtitleLanguages = settings.subtitleLanguages
        preset.embedSubtitles = settings.subtitleMode == .embed
        preset.subtitleFormat = settings.subtitleFormat
        preset.embedThumbnail = settings.embedThumbnail
        preset.embedMetadata = settings.embedMetadata
        preset.embedChapters = settings.embedChapters
        preset.playlistSubfolder = settings.playlistSubfolder
        self.preset = preset
    }

    static func live() -> AppModel {
        // Before the folders and the prefs are read: one copy of an older install, if any.
        RenameMigration.runIfNeeded(newKeys: SettingKey.allCases.map(\.rawValue))
        AppPaths.prepareDirectories()
        let settings = SettingsStore()
        let binaries = BinaryManager.resolve(ytDlpOverride: settings.ytDlpPath, ffmpegOverride: settings.ffmpegPath)
        let engine = DownloadEngine(binaries: binaries)
        let scheduler = DownloadScheduler(engine: engine)
        return AppModel(settings: settings, engine: engine, scheduler: scheduler, binaries: binaries)
    }

    // MARK: - Derived collections

    var activeItems: [DownloadItem] { items.filter { $0.state.isActive } }
    var waitingItems: [DownloadItem] { items.filter { $0.state.isWaiting } }
    var pausedItems: [DownloadItem] { items.filter { $0.state == .paused } }
    var completedItems: [DownloadItem] { items.filter { $0.state == .completed } }
    var failedItems: [DownloadItem] { items.filter { $0.state == .failed } }
    var activeCount: Int { activeItems.count }
    var queuedCount: Int { waitingItems.count + pausedItems.count }

    var totalSpeed: Double {
        items.filter { $0.state == .downloading }.reduce(0) { $0 + $1.speedBps }
    }

    var aggregateProgress: Double {
        let running = items.filter { $0.state.isActive }
        guard !running.isEmpty else { return 0 }
        return running.reduce(0) { $0 + $1.progress } / Double(running.count)
    }

    var engineReady: Bool {
        BinaryManager.isExecutable(binaries.ytDlp.path)
    }

    var destinationLabel: String {
        let path = settings.outputFolder
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }

    var diskFreeLabel: String {
        guard let diskFree else { return "—" }
        return diskFree.byteSizeLabel + " free"
    }

    func freeSpace(at folder: URL) -> Int64 {
        AppPaths.freeSpace(at: folder) ?? 0
    }

    // MARK: - Bootstrap

    func bootstrap() async {
        guard !isBootstrapped else { return }
        isBootstrapped = true
        AppPaths.prepareDirectories()

        let (stream, continuation) = AsyncStream<SchedulerEvent>.makeStream()
        await scheduler.setSink { event in continuation.yield(event) }
        Task { @MainActor [weak self] in
            for await event in stream {
                self?.handleSchedulerEvent(event)
            }
        }

        await scheduler.configure(concurrency: settings.concurrency, delaySeconds: settings.delaySeconds)

        let state = await store.load()
        items = state.items
        library = state.library
        history = state.history

        for index in items.indices where items[index].state.isActive || items[index].state == .queued {
            items[index].state = .queued
            items[index].progress = 0
            items[index].speedBps = 0
        }

        refreshEngineInfo()
        updateDiskFree()

        if !engineReady {
            showOnboarding = true
        } else if settings.autoResume {
            for item in items where item.state == .queued && item.retryCount < 3 {
                submit(item)
            }
        }
        // Every start follows the site: a newer engine lands by itself, with no prompt.
        Task { await autoUpdateEngine() }
        refreshClipboardIfChanged()
        // System Settings can turn the login item off; the switch follows it.
        if settings.launchAtLogin != LaunchAtLogin.isEnabled {
            settings.launchAtLogin = LaunchAtLogin.isEnabled
        }
        if settings.dropPanel {
            DropPanelController.shared.show(model: self)
        }
#if DEBUG
        let snapshotEnvironment = ProcessInfo.processInfo.environment
        if let raw = snapshotEnvironment["VIDSINK_SNAPSHOT_SECTION"],
           let requested = SidebarSection(rawValue: raw) {
            section = requested
        }
        if let raw = snapshotEnvironment["VIDSINK_SNAPSHOT_LIBRARY_TAB"],
           let requested = LibraryTab(rawValue: raw) {
            libraryTab = requested
        }
        if snapshotEnvironment["VIDSINK_SNAPSHOT_ONBOARDING"] == "1" {
            showOnboarding = true
        }
        if snapshotEnvironment["VIDSINK_DEMO_DROP_PANEL"] == "1" {
            setDropPanelVisible(true)
        }
        if snapshotEnvironment["VIDSINK_DEMO_MENU_BAR_ONLY"] == "1" {
            setMenuBarOnly(true)
        }
        if snapshotEnvironment["VIDSINK_DEMO_LOGINITEM"] == "1" {
            let on = LaunchAtLogin.set(true)
            print("login item register=\(on) status=\(LaunchAtLogin.statusValue)")
            let off = LaunchAtLogin.set(false)
            print("login item unregister=\(off) status=\(LaunchAtLogin.statusValue)")
        }
        if snapshotEnvironment["VIDSINK_TRACE_POLICY"] == "1" {
            print("policy=\(NSApp.activationPolicy().rawValue) menuBarOnly=\(settings.menuBarOnly) icon=\(settings.menuBarIcon)")
        }
        await applyDebugLaunchHooks()
        DebugSnapshot.captureIfRequested()
#endif
    }

#if DEBUG
    /// Lets the app open straight on a real link while developing:
    /// `VIDSINK_DEMO_URL=https://… VIDSINK_DEMO_DOWNLOAD=1 VidSink.app/Contents/MacOS/VidSink`
    private func applyDebugLaunchHooks() async {
        let environment = ProcessInfo.processInfo.environment
        guard let url = environment["VIDSINK_DEMO_URL"], !url.isEmpty else { return }
        await performProbe(url)
        if let height = environment["VIDSINK_DEMO_QUALITY"],
           qualityOptions.contains(where: { $0.id == "video-\(height)" }) {
            selectedQualityID = "video-\(height)"
        }
        if environment["VIDSINK_DEMO_DOWNLOAD"] == "1", canDownload {
            requestDownload()
            section = .queue
        }
        // Playlist review: open the picker, or queue the first N entries into a named folder.
        if environment["VIDSINK_DEMO_PLAYLIST_AUDIO"] == "1" {
            preset.audioOnly = true
            playlistAudioOnly = true
        }
        if environment["VIDSINK_DEMO_PLAYLIST_PICKER"] == "1" {
            openPlaylistPicker()
        }
        if let raw = environment["VIDSINK_DEMO_PLAYLIST_PICK"], let count = Int(raw), count > 0 {
            playlistSelection = Set(playlistEntries.prefix(count).map(\.id))
            if let height = environment["VIDSINK_DEMO_PLAYLIST_HEIGHT"], let value = Int(height) {
                playlistMaxHeight = value
            }
            if environment["VIDSINK_DEMO_PLAYLIST_AUDIO"] == "1" {
                playlistAudioOnly = true
            }
            if let folder = environment["VIDSINK_DEMO_FOLDER"], !folder.isEmpty {
                playlistFolderName = folder
            }
            confirmPlaylistSelection()
            if environment["VIDSINK_DEMO_PLAYLIST_UNDO"] == "1" {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(4))
                    undoPlaylistBatch()
                }
            }
        }
        // A snapshot of one screen while a download runs, e.g. VIDSINK_DEMO_SECTION=downloads.
        if let raw = environment["VIDSINK_DEMO_SECTION"], let requested = SidebarSection(rawValue: raw) {
            section = requested
        }
        // Scripted controls for a test run, e.g. "pause:3,resume:6,cancel:10".
        if let script = environment["VIDSINK_DEMO_CONTROL"] {
            for step in script.split(separator: ",") {
                let parts = step.split(separator: ":")
                guard parts.count == 2, let seconds = Double(parts[1]) else { continue }
                let action = String(parts[0])
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(seconds))
                    guard let item = items.first(where: { $0.state == .downloading })
                        ?? items.first(where: { $0.state == .paused }) else { return }
                    switch action {
                    case "pause": pause(item)
                    case "resume": resume(item)
                    case "cancel": cancel(item)
                    default: break
                    }
                }
            }
        }
    }
#endif

    func refreshEngineInfo() {
        binaries = BinaryManager.resolve(ytDlpOverride: settings.ytDlpPath, ffmpegOverride: settings.ffmpegPath)
        ytDlpVersion = BinaryManager.toolVersion(binaries.ytDlp)
        ffmpegVersion = BinaryManager.toolVersion(binaries.ffmpeg)
        Task { await engine.updateBinaries(binaries) }
        Task { await scheduler.configure(concurrency: settings.concurrency, delaySeconds: settings.delaySeconds) }
        engineUpdate = .idle
    }

    // MARK: - Engine update

    /// True when a newer yt-dlp than the bundled one was downloaded.
    var hasDownloadedEngine: Bool {
        FileManager.default.isExecutableFile(atPath: EngineUpdater.installedFile.path)
    }

    var engineSource: String {
        BinaryManager.ytDlpSource(binaries.ytDlp.path)
    }

    /// Downloads the latest yt-dlp into App Support and uses it from now on.
    /// The person never reinstalls VidSink to follow a change on a site.
    func updateEngine() async {
        guard engineUpdate != .working else { return }
        guard activeCount == 0, waitingItems.isEmpty, pausedItems.isEmpty else {
            showToast("Finish or pause the queue, then update the engine.", kind: .info)
            return
        }
        let before = ytDlpVersion
        engineUpdate = .working
        do {
            let release = try await EngineUpdater.update(channel: settings.engineChannel)
            refreshEngineInfo()
            if let before, !EngineUpdater.isNewer(release.version, than: before) {
                engineUpdate = .current(release.version)
                showToast("The engine is up to date.", kind: .success)
            } else {
                engineUpdate = .updated(release.version)
                showToast("Engine updated to \(release.version).", kind: .success)
            }
        } catch {
            engineUpdate = .failed(error.localizedDescription)
            showToast("The engine was not updated.", kind: .failure)
        }
    }

    /// Drops the downloaded yt-dlp, so the copy inside the app runs again.
    func useBundledEngine() {
        guard activeCount == 0, waitingItems.isEmpty, pausedItems.isEmpty else {
            showToast("Finish or pause the queue, then change the engine.", kind: .info)
            return
        }
        EngineUpdater.removeInstalled()
        refreshEngineInfo()
        showToast("The engine inside the app is in use again.", kind: .info)
    }

    /// Runs on every start, with no prompt. The download is safe while the queue works; the file
    /// is swapped in at the first quiet moment, so an engine never changes under a download.
    private func autoUpdateEngine() async {
        guard settings.autoUpdateEngine, engineReady else { return }
        do {
            // The version is read first, so a start with nothing new downloads nothing.
            guard let fetched = try await EngineUpdater.fetchIfNewer(channel: settings.engineChannel) else { return }
            // A long queue is normal. Fifteen minutes of waiting is enough for one launch.
            for _ in 0..<60 {
                if activeCount == 0 { break }
                try? await Task.sleep(nanoseconds: 15_000_000_000)
            }
            guard activeCount == 0 else {
                try? FileManager.default.removeItem(at: fetched.file)
                return
            }
            guard let version = try EngineUpdater.installIfNewer(fetched) else { return }
            refreshEngineInfo()
            engineUpdate = .updated(version)
            showToast("Engine updated to \(version).", kind: .success)
        } catch {
            // A laptop with no network at launch is normal. The next start tries again.
        }
    }

    func updateDiskFree() {
        diskFree = AppPaths.freeSpace(at: settings.destinationURL)
    }

    // MARK: - Toast and persistence

    func showToast(_ text: String, kind: ToastMessage.Kind = .info, actionTitle: String? = nil) {
        withAnimation(Motion.enter) {
            toast = ToastMessage(text: text, kind: kind, actionTitle: actionTitle)
        }
        let current = toast?.id
        // An offer needs time to reach for: Undo stays ten seconds, a plain note four.
        let lifetime: Double = actionTitle == nil ? 4 : 10
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(lifetime))
            if toast?.id == current {
                withAnimation(Motion.popover) { toast = nil }
            }
        }
    }

    func dismissToast() {
        withAnimation(Motion.popover) { toast = nil }
    }

    // MARK: - Menu bar and login item

    /// Menu bar only: no Dock icon, no App menu. The window opens from the bar.
    func setMenuBarOnly(_ enabled: Bool) {
        settings.menuBarOnly = enabled
        if enabled {
            // Without an icon in the bar there would be no way back in.
            settings.menuBarIcon = true
            NSApp.setActivationPolicy(.accessory)
        } else {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    /// Asks macOS for a login item and keeps the switch honest when it refuses.
    func setLaunchAtLogin(_ enabled: Bool) {
        settings.launchAtLogin = enabled
        guard LaunchAtLogin.set(enabled) else {
            settings.launchAtLogin = LaunchAtLogin.isEnabled
            showToast("macOS refused the login item. Move VidSink to Applications, then try again.", kind: .failure)
            return
        }
    }

    // MARK: - Drop panel

    /// Shows or hides the small always-on-top window that takes a dropped link.
    func setDropPanelVisible(_ visible: Bool) {
        settings.dropPanel = visible
        if visible {
            DropPanelController.shared.show(model: self)
        } else {
            DropPanelController.shared.hide()
        }
    }

    func scheduleSave() {
        saveTask?.cancel()
        let snapshot = PersistedState(items: items, library: library, history: history)
        saveTask = Task { [store] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await store.save(snapshot)
        }
    }

    // MARK: - Scheduler events

    private func handleSchedulerEvent(_ event: SchedulerEvent) {
        switch event {
        case .started(let id):
            mutate(id) { item in
                item.state = .downloading
                item.startedAt = item.startedAt ?? Date()
                item.phase = .download
                item.errorMessage = nil
                item.errorCode = nil
            }
        case .event(let id, let engineEvent):
            handleEngineEvent(id: id, event: engineEvent)
        case .leftQueue(let id):
            if let item = items.first(where: { $0.id == id }), !item.state.isTerminal {
                mutate(id) { $0.state = .failed }
            }
        }
    }

    private func handleEngineEvent(id: UUID, event: EngineEvent) {
        switch event {
        case .started:
            mutate(id) { $0.state = .downloading }
        case .progress(let progress):
            mutate(id) { item in
                item.state = .downloading
                item.bytesDownloaded = progress.bytesDownloaded
                if let total = progress.bytesTotal, total > 0 {
                    item.bytesTotal = total
                    item.progress = min(1, Double(progress.bytesDownloaded) / Double(total))
                } else if let hint = item.sizeHint, hint > 0 {
                    item.progress = min(1, Double(progress.bytesDownloaded) / Double(hint))
                }
                item.speedBps = progress.speedBps
                item.etaSeconds = progress.etaSeconds
            }
            scheduleSaveThrottled()
        case .phase(let phase):
            mutate(id) { item in
                item.phase = phase
                switch phase {
                case .merge, .postprocess: item.state = .postprocessing
                case .move: item.state = .moving
                default: break
                }
            }
        case .note(let line):
            var buffer = logBuffer[id] ?? []
            buffer.append(line)
            if buffer.count > 100 { buffer.removeFirst(buffer.count - 100) }
            logBuffer[id] = buffer
            if let item = items.first(where: { $0.id == id }), item.state == .preparing {
                mutate(id) { $0.state = .downloading }
            }
        case .outputFile(let path):
            mutate(id) { $0.outputPath = path }
        case .finished:
            finish(id)
        case .failed(let failure):
            fail(id, failure)
        }
    }

    private var lastSave = Date.distantPast
    private func scheduleSaveThrottled() {
        guard Date().timeIntervalSince(lastSave) > 1.0 else { return }
        lastSave = Date()
        scheduleSave()
    }

    // MARK: - Item mutation helpers

    func mutate(_ id: UUID, _ change: (inout DownloadItem) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[index])
        if items[index].state.isTerminal { scheduleSave() }
    }

    private func finish(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        var item = items[index]
        // An item queued from a bare link can still carry the id as its title. The file it
        // just wrote knows the real one.
        if Self.looksLikePlaceholder(item.title, for: item.url),
           let path = item.outputPath, let name = Self.title(fromFile: path) {
            item.title = name
        }
        item.state = .completed
        item.progress = 1
        item.speedBps = 0
        item.etaSeconds = 0
        item.finishedAt = Date()
        if let path = item.outputPath {
            let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size]) as? NSNumber
            item.bytesTotal = size?.int64Value ?? item.bytesTotal ?? item.bytesDownloaded
        } else {
            item.bytesTotal = item.bytesTotal ?? item.bytesDownloaded
        }
        items[index] = item
        logBuffer[id] = nil

        if let path = item.outputPath {
            addToLibrary(item: item, path: path)
        }
        recordHistory(item: item, status: .completed)
        VidSinkNotifications.downloadFinished(title: item.title, path: item.outputPath)
        if settings.sounds { NSSound(named: "Glass")?.play() }
        updateDockBadge()
        updateDiskFree()
        scheduleSave()
        if section == .downloads, activeCount == 0 {
            showToast("Saved \(item.title)", kind: .success)
        }
    }

    /// File name without its extension, and without a " [id]" suffix, if the template still asks for one.
    static func title(fromFile path: String) -> String? {
        var name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        if name.hasSuffix("]"), let range = name.range(of: " [", options: .backwards) {
            name = String(name[..<range.lowerBound])
        }
        return name.isEmpty ? nil : name
    }

    private func fail(_ id: UUID, _ failure: EngineFailure) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        var item = items[index]
        if failure.code == .canceled {
            item.state = .canceled
            items[index] = item
            recordHistory(item: item, status: .canceled)
            logBuffer[id] = nil
            scheduleSave()
            return
        }
        // YouTube often refuses the caption request (HTTP 429) while the video itself is fine.
        // yt-dlp treats that as a fatal error, so drop the captions and start the video again.
        let failureText = "\(failure.message) \(failure.detail ?? "")".lowercased()
        if failureText.contains("subtitle"), item.skipSubtitles != true, !item.preset.subtitlesOnly,
           item.preset.writeSubtitles || item.preset.embedSubtitles,
           item.retryCount < max(1, settings.retries) {
            items[index].skipSubtitles = true
            scheduleSave()
            showToast("The captions were refused. Downloading without them.", kind: .info)
            Task { @MainActor in
                guard let current = self.items.first(where: { $0.id == id }) else { return }
                self.retry(current)
            }
            return
        }

        // A rate limit is temporary: wait a minute, then try again (SPEC §6.6).
        if failure.code == .rateLimited, item.retryCount < max(1, settings.retries) {
            item.state = .failed
            item.speedBps = 0
            item.errorCode = .rateLimited
            item.errorMessage = "The site is rate-limiting. Retrying in a minute"
            item.finishedAt = Date()
            items[index] = item
            logBuffer[id] = nil
            scheduleSave()
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(60))
                guard let current = self.items.first(where: { $0.id == id }),
                      current.state == .failed, current.errorCode == .rateLimited else { return }
                self.retry(current)
            }
            return
        }
        item.state = .failed
        item.speedBps = 0
        item.errorCode = failure.code
        item.errorMessage = failure.message
        item.errorLog = (logBuffer[id] ?? []).suffix(100).joined(separator: "\n")
        item.finishedAt = Date()
        items[index] = item
        logBuffer[id] = nil
        recordHistory(item: item, status: .failed)
        VidSinkNotifications.downloadFailed(title: item.title, message: failure.message)
        if settings.sounds { NSSound(named: "Basso")?.play() }
        updateDockBadge()
        scheduleSave()
    }

    private func addToLibrary(item: DownloadItem, path: String) {
        library.removeAll { $0.path == path }
        let entry = LibraryItem(
            path: path,
            title: item.title,
            url: item.url,
            sourceLabel: item.domain,
            qualityLabel: item.qualityLabel,
            bytes: (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.int64Value ?? item.bytesTotal,
            duration: item.duration,
            thumbnailURL: item.thumbnailURL,
            isAudio: item.isAudio
        )
        library.insert(entry, at: 0)
    }

    func recordHistory(item: DownloadItem, status: DownloadState) {
        let record = HistoryRecord(
            url: item.url,
            canonicalURL: item.canonicalURL,
            title: item.title,
            extractor: item.extractor,
            qualityLabel: item.qualityLabel,
            bytes: item.bytesTotal ?? item.bytesDownloaded,
            duration: item.duration,
            status: status,
            errorMessage: item.errorMessage,
            destinationPath: item.outputPath,
            startedAt: item.startedAt ?? item.createdAt,
            finishedAt: Date(),
            downloadId: item.downloadId,
            thumbnailURL: item.thumbnailURL
        )
        history.insert(record, at: 0)
        if history.count > 5000 { history.removeLast(history.count - 5000) }
    }

    /// Called on quit: one synchronous write, then stop every engine process.
    func shutdown() {
        let state = PersistedState(items: items, library: library, history: history)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(state) {
            try? FileManager.default.createDirectory(at: AppPaths.appSupport, withIntermediateDirectories: true)
            try? data.write(to: AppPaths.storeFile, options: .atomic)
        }
        Task { await scheduler.cancelAll() }
    }

    func updateDockBadge() {
        guard settings.dockBadge else {
            NSApp.dockTile.badgeLabel = nil
            return
        }
        let finished = items.filter { $0.state == .completed && ($0.finishedAt.map { Date().timeIntervalSince($0) < 60 } ?? false) }.count
        NSApp.dockTile.badgeLabel = finished > 0 ? "\(finished)" : nil
    }
}
