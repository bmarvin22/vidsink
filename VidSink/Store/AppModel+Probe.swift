import Foundation
import SwiftUI
import AppKit

// MARK: - Links in, probe out

extension AppModel {
    var selectedQuality: QualityOption? {
        qualityOptions.first { $0.id == selectedQualityID } ?? qualityOptions.first
    }

    var canDownload: Bool {
        if case .ready = probeState { return selectedQuality != nil }
        return false
    }

    var estimatedBytes: Int64? {
        selectedQuality?.estimatedBytes
    }

    /// Clipboard watch, called when the app becomes active (F-86).
    func refreshClipboardIfChanged() {
        let board = NSPasteboard.general
        guard board.changeCount != lastPasteboardChange else { return }
        lastPasteboardChange = board.changeCount
        guard let text = board.string(forType: .string), CanonicalURL.isWebURL(text) else {
            clipboardSuggestion = nil
            return
        }
        guard CanonicalURL.normalize(text) != CanonicalURL.normalize(urlText) else { return }
        clipboardSuggestion = text
        if settings.autoDownloadOnPaste, !isTextFieldFocused {
            handleIncomingText(text)
        }
    }


    func pasteFromClipboard() {
        guard let text = NSPasteboard.general.string(forType: .string) else {
            showToast("The clipboard is empty")
            return
        }
        handleIncomingText(text)
    }

    func acceptClipboardSuggestion() {
        guard let suggestion = clipboardSuggestion else { return }
        clipboardSuggestion = nil
        handleIncomingText(suggestion)
    }

    func dismissClipboardSuggestion() {
        clipboardSuggestion = nil
    }

    /// Accepts one link, several links on separate lines, or a dropped .txt/.csv.
    func handleIncomingText(_ text: String) {
        let urls = CanonicalURL.extractURLs(from: text)
        guard !urls.isEmpty else {
            showToast("That is not a web link", kind: .failure)
            return
        }
        if urls.count > 1 {
            for url in urls {
                var item = baseItem(url: url, title: URL(string: url)?.lastPathComponent.removingPercentEncoding ?? url)
                if item.title.isEmpty { item.title = url }
                commit(item)
            }
            showToast("Added \(urls.count) links to the queue", kind: .info)
            section = .queue
            return
        }
        urlText = urls[0]
        clipboardSuggestion = nil
        runProbe(urls[0])
    }

    func handleIncomingURL(_ url: URL) {
        guard url.isFileURL else { return }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        handleIncomingText(text)
    }

    /// Debounced probe, 350 ms after the last keystroke (SPEC §3.2).
    func scheduleProbe(for text: String) {
        probeTask?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard CanonicalURL.isWebURL(trimmed) else {
            probe = nil
            probeState = trimmed.isEmpty ? .idle : .idle
            qualityOptions = []
            selectedQualityID = nil
            return
        }
        probeTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await performProbe(trimmed)
        }
    }

    func runProbe(_ text: String) {
        probeTask?.cancel()
        urlText = text
        probeTask = Task { @MainActor in
            await performProbe(text)
        }
    }

    func cancelProbe() {
        probeTask?.cancel()
        probeState = .idle
    }

    func performProbe(_ raw: String) async {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard CanonicalURL.isWebURL(trimmed) else { return }
        guard engineReady else {
            probeState = .failed("The download engine is missing. Set it up first.")
            showOnboarding = true
            return
        }
        probeState = .probing
        probe = nil
        qualityOptions = []
        selectedQualityID = nil
        urlText = trimmed

        let request = ProbeRequest(
            url: trimmed,
            cookiesFile: settings.cookieSource == .file ? URL(fileURLWithPath: (settings.cookieFile as NSString).expandingTildeInPath) : nil,
            cookiesFromBrowser: settings.cookieSource.isBrowser ? settings.cookieSource.rawValue : nil,
            proxy: settings.proxy.isEmpty ? nil : settings.proxy,
            extractorArgs: extractorArgs(),
            playerClient: settings.playerClient == "default" ? nil : settings.playerClient,
            jsRuntime: binaries.deno,
            binaries: binaries
        )

        do {
            let result = try await engine.probe(request)
            guard !Task.isCancelled else { return }
            applyProbe(result)
        } catch let failure as EngineFailure {
            guard !Task.isCancelled else { return }
            probeState = .failed(failure.message)
        } catch {
            guard !Task.isCancelled else { return }
            probeState = .failed(error.localizedDescription)
        }
    }

    private func applyProbe(_ result: MediaProbe) {
        probe = result
        if !recentProbes.contains(where: { CanonicalURL.normalize($0.webpageURL ?? "") == CanonicalURL.normalize(result.webpageURL ?? "") }) {
            recentProbes.insert(result, at: 0)
            if recentProbes.count > 8 { recentProbes.removeLast(recentProbes.count - 8) }
        }
        let context = FormatSelector.Context(
            maxHeight: settings.maxHeight,
            preferCodec: settings.preferCodec,
            preferHDR: settings.preferHDR,
            container: preset.container,
            audioFormat: preset.audioFormat,
            audioBitrate: preset.audioBitrate
        )
        qualityOptions = FormatSelector.options(for: result, context: context)
        selectedQualityID = qualityOptions.first?.id
        preset.subtitleLanguages = resolvedSubtitleLanguages(for: result)
        preset.writeSubtitles = settings.subtitlesEnabled && !preset.subtitleLanguages.isEmpty
        probeState = .ready
        // A playlist is a list, not one file: ask which videos and what quality right away.
        autoOpenPlaylistPicker(for: result)
    }

    private func resolvedSubtitleLanguages(for result: MediaProbe) -> [String] {
        guard settings.subtitlesEnabled else { return [] }
        var available = Set(result.subtitleLanguages)
        if settings.includeAutoCaptions { available.formUnion(result.autoCaptionLanguages) }
        let wanted = settings.subtitleLanguages.filter { available.contains($0) }
        if !wanted.isEmpty { return wanted }
        if available.contains("en") { return ["en"] }
        return available.sorted().prefix(1).map { $0 }
    }

    private func extractorArgs() -> String? {
        var args: [String] = []
        if settings.playerClient != "default", settings.playerClient != "youtube" {
            args.append("youtube:player_client=\(settings.playerClient)")
        }
        return args.isEmpty ? nil : args.joined(separator: ";")
    }

    func refreshQualityOptions() {
        guard let probe else { return }
        let context = FormatSelector.Context(
            maxHeight: settings.maxHeight,
            preferCodec: settings.preferCodec,
            preferHDR: settings.preferHDR,
            container: preset.container,
            audioFormat: preset.audioFormat,
            audioBitrate: preset.audioBitrate
        )
        qualityOptions = FormatSelector.options(for: probe, context: context)
        if !qualityOptions.contains(where: { $0.id == selectedQualityID }) {
            selectedQualityID = qualityOptions.first?.id
        }
    }

    func clearProbe() {
        probeTask?.cancel()
        probe = nil
        probeState = .idle
        qualityOptions = []
        selectedQualityID = nil
        urlText = ""
    }

    // MARK: - Enqueue

    /// Builds the queue item for the current probe and the chosen quality.
    func requestDownload() {
        guard let probe, let option = selectedQuality else { return }
        var preset = self.preset
        preset.audioOnly = option.kind == .audio
        preset.height = option.height

        var item = DownloadItem(
            url: probe.webpageURL ?? urlText,
            canonicalURL: CanonicalURL.normalize(probe.webpageURL ?? urlText),
            title: probe.displayTitle
        )
        item.uploader = probe.uploader ?? probe.channel
        item.extractor = probe.extractor
        item.thumbnailURL = probe.bestThumbnailURL?.absoluteString
        item.duration = probe.duration
        item.preset = preset
        item.formatSelection = option.formatSelection
        item.qualityLabel = option.kind == .audio ? "Audio"
            : (option.tierLabel ?? option.height.map { "\($0)p" } ?? "Best")
        item.sizeHint = option.estimatedBytes
        item.isLive = probe.isLiveStream
        item.destinationFolder = settings.outputFolder
        item.filenameTemplate = settings.filenameTemplate
        item.headers = probe.webpageURL.map { ["Referer": $0] } ?? [:]

        if settings.confirmDestination {
            pendingDestinationItem = item
            showConfirmDestination = true
            return
        }
        commit(item)
    }

    /// Real title, artwork and length for an item queued straight from a link.
    func fillMetadata(for id: UUID) async {
        guard engineReady, let queued = items.first(where: { $0.id == id }) else { return }
        let request = ProbeRequest(
            url: queued.url,
            cookiesFile: settings.cookieSource == .file ? URL(fileURLWithPath: (settings.cookieFile as NSString).expandingTildeInPath) : nil,
            cookiesFromBrowser: settings.cookieSource.isBrowser ? settings.cookieSource.rawValue : nil,
            proxy: settings.proxy.isEmpty ? nil : settings.proxy,
            extractorArgs: extractorArgs(),
            playerClient: settings.playerClient == "default" ? nil : settings.playerClient,
            jsRuntime: binaries.deno,
            binaries: binaries
        )
        guard let result = try? await engine.probe(request) else { return }
        mutate(id) { item in
            if Self.looksLikePlaceholder(item.title, for: item.url),
               let title = result.title, !title.isEmpty {
                item.title = title
            }
            if let uploader = result.uploader ?? result.channel { item.uploader = uploader }
            if let thumbnail = result.thumbnail { item.thumbnailURL = thumbnail }
            if let duration = result.duration { item.duration = duration }
            if let extractor = result.extractor { item.extractor = extractor }
            if result.isLive == true { item.isLive = true }
        }
    }

    /// True while a title is still the link itself, e.g. `https://youtu.be/<id>` taking `<id>`.
    static func looksLikePlaceholder(_ title: String, for url: String) -> Bool {
        if title.isEmpty { return true }
        let tail = URL(string: url)?.lastPathComponent.removingPercentEncoding ?? url
        return title == tail || title == url
    }

    func enqueue(url: String, quality: QualityOption? = nil) {
        var item = baseItem(url: url, title: URL(string: url)?.lastPathComponent.removingPercentEncoding ?? url)
        if let quality {
            item.formatSelection = quality.formatSelection
            item.qualityLabel = quality.kind == .audio ? "Audio"
                : (quality.tierLabel ?? quality.height.map { "\($0)p" } ?? "Best")
            item.preset.audioOnly = quality.kind == .audio
            item.preset.height = quality.height
            item.sizeHint = quality.estimatedBytes
        }
        commit(item)
    }

    func baseItem(url: String, title: String) -> DownloadItem {
        var item = DownloadItem(url: url, canonicalURL: CanonicalURL.normalize(url), title: title)
        item.extractor = CanonicalURL.host(url)
        item.preset = preset
        item.preset.audioOnly = false
        item.destinationFolder = settings.outputFolder
        item.filenameTemplate = settings.filenameTemplate
        item.formatSelection = "bv*+ba/b"
        item.qualityLabel = "Best"
        return item
    }

    /// Duplicate gate, then queue.
    func commit(_ item: DownloadItem) {
        if let entry = library.first(where: { CanonicalURL.normalize($0.url) == item.canonicalURL }) {
            let existingPath = entry.path
            switch settings.duplicatePolicy {
            case .ask:
                duplicatePrompt = DuplicatePrompt(item: item, existingPath: existingPath)
                return
            case .skip:
                showToast("Already in the library")
                clearProbe()
                return
            case .replace:
                deleteLibraryItem(entry, removeFile: false)
            case .number:
                break
            }
        } else if let previous = existingHistory(for: item) {
            switch settings.duplicatePolicy {
            case .ask:
                duplicatePrompt = DuplicatePrompt(item: item, existingPath: previous)
                return
            case .skip:
                showToast("Already downloaded")
                clearProbe()
                return
            default:
                break
            }
        }
        submit(item)
    }

    private func existingHistory(for item: DownloadItem) -> String? {
        guard let record = history.first(where: { $0.canonicalURL == item.canonicalURL && $0.status == .completed }) else { return nil }
        return record.destinationPath
    }

    func resolveDuplicate(_ choice: DuplicateChoice) {
        guard let prompt = duplicatePrompt else { return }
        duplicatePrompt = nil
        switch choice {
        case .keepBoth, .replace:
            submit(prompt.item)
        case .skip:
            clearProbe()
        }
    }

    enum DuplicateChoice: Sendable { case keepBoth, replace, skip }

    func submit(_ item: DownloadItem) {
        var item = item
        if item.preset.audioOnly { item.formatSelection = "bestaudio/best" }
        item.state = .queued
        item.bytesDownloaded = 0
        item.speedBps = 0
        item.etaSeconds = nil
        // Resuming after a relaunch submits an item that is already in the list.
        if let existing = items.firstIndex(where: { $0.id == item.id }) {
            items[existing] = item
        } else {
            items.insert(item, at: 0)
        }
        // A link queued from the scheme, a bulk paste or a Shortcut arrives without its
        // title. Fill it in in the background; the download never waits for it.
        if Self.looksLikePlaceholder(item.title, for: item.url) {
            Task { await fillMetadata(for: item.id) }
        }
        probe = nil
        probeState = .idle
        qualityOptions = []
        selectedQualityID = nil
        urlText = ""
        scheduleSave()

        let folder = URL(fileURLWithPath: item.destinationFolder ?? settings.outputFolder)
        let needed = item.sizeHint ?? 0
        let free = AppPaths.freeSpace(at: folder) ?? 0
        if free > 0, free < 2_000_000_000 || (needed > 0 && free < needed + 500_000_000) {
            mutate(item.id) { $0.state = .failed; $0.errorCode = .diskFull; $0.errorMessage = EngineErrorCode.diskFull.message }
            showToast("Not enough disk space in \(destinationLabel)", kind: .failure)
            return
        }

        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let plan = buildPlan(item)
        Task {
            await scheduler.submit(plan, priority: item.priority)
            await scheduler.configure(concurrency: settings.concurrency, delaySeconds: settings.delaySeconds)
        }
        updateDockBadge()
    }

    func buildPlan(_ item: DownloadItem) -> DownloadPlan {
        var plan = DownloadPlan(
            item: item,
            selection: item.formatSelection ?? "bv*+ba/b",
            tempDirectory: AppPaths.temp.appendingPathComponent(item.id.uuidString, isDirectory: true),
            binaries: binaries,
            numberPlaylistFiles: settings.numberPlaylistFiles
        )
        plan.postAction = item.preset.audioOnly ? .audioOnly : settings.postAction
        plan.hardwareEncode = settings.hardwareEncode
        plan.audioFormat = item.preset.audioFormat
        plan.audioBitrate = item.preset.audioBitrate
        plan.container = item.preset.container
        plan.subtitleLangs = (item.preset.writeSubtitles && item.skipSubtitles != true) ? item.preset.subtitleLanguages : []
        plan.embedSubtitles = item.preset.embedSubtitles && settings.subtitleMode == .embed
        plan.subtitleFormat = settings.subtitleFormat
        plan.subtitlesOnly = item.preset.subtitlesOnly
        plan.includeAutoCaptions = settings.includeAutoCaptions
        plan.embedThumbnail = settings.embedThumbnail
        plan.embedMetadata = settings.embedMetadata
        plan.embedChapters = settings.embedChapters
        plan.sponsorBlock = item.preset.sponsorBlock
        plan.trimStart = item.preset.trimRange?.start
        plan.trimEnd = item.preset.trimRange?.end
        plan.cookiesFile = settings.cookieSource == .file ? URL(fileURLWithPath: (settings.cookieFile as NSString).expandingTildeInPath) : nil
        plan.cookiesFromBrowser = settings.cookieSource.isBrowser ? settings.cookieSource.rawValue : nil
        plan.proxy = settings.proxy.isEmpty ? nil : settings.proxy
        plan.rateLimitBps = settings.throttleKBps > 0 ? Int64(settings.throttleKBps) * 1024 : nil
        plan.fragmentConcurrency = settings.fragmentConcurrency
        plan.retries = settings.retries
        plan.extractorArgs = extractorArgs()
        plan.playerClient = settings.playerClient == "default" ? nil : settings.playerClient
        plan.jsRuntime = binaries.deno
        plan.customArgs = settings.parsedCustomArgs
        plan.playlistItems = item.preset.playlistItems.isEmpty ? nil : item.preset.playlistItems
        plan.playlistSubfolder = settings.playlistSubfolder
        return plan
    }
}
