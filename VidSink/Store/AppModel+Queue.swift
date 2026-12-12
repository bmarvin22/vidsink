import Foundation
import SwiftUI
import AppKit

// MARK: - Queue controls

extension AppModel {
    func pause(_ item: DownloadItem) {
        mutate(item.id) { $0.state = .paused; $0.speedBps = 0 }
        Task { await scheduler.pause(item.id) }
    }

    func resume(_ item: DownloadItem) {
        mutate(item.id) { $0.state = .downloading }
        Task { await scheduler.resume(item.id) }
    }

    func cancel(_ item: DownloadItem) {
        Task { await scheduler.cancel(item.id) }
        mutate(item.id) { item in
            item.state = .canceled
            item.speedBps = 0
            item.finishedAt = Date()
        }
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            recordHistory(item: items[index], status: .canceled)
        }
        scheduleSave()
    }

    func retry(_ item: DownloadItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].state = .queued
        items[index].retryCount += 1
        items[index].bytesDownloaded = 0
        items[index].progress = 0
        items[index].errorMessage = nil
        items[index].errorCode = nil
        items[index].errorLog = nil
        scheduleSave()
        let restored = items[index]
        let plan = buildPlan(restored)
        Task { await scheduler.submit(plan, priority: restored.priority) }
    }

    func remove(_ item: DownloadItem) {
        Task { await scheduler.remove(item.id) }
        items.removeAll { $0.id == item.id }
        scheduleSave()
        updateDockBadge()
    }

    func clearCompleted() {
        items.removeAll { $0.state == .completed || $0.state == .canceled }
        scheduleSave()
        updateDockBadge()
    }

    func retryFailed() {
        for item in failedItems { retry(item) }
    }

    func pauseAll() {
        isPausedAll = true
        for item in items where item.state == .downloading || item.state == .postprocessing {
            mutate(item.id) { $0.state = .paused; $0.speedBps = 0 }
        }
        Task { await scheduler.pauseAll() }
    }

    func resumeAll() {
        isPausedAll = false
        for item in items where item.state == .paused {
            mutate(item.id) { $0.state = .downloading }
        }
        Task { await scheduler.resumeAll() }
    }

    func setPriority(_ item: DownloadItem, priority: Int) {
        mutate(item.id) { $0.priority = priority }
        if item.state == .queued {
            let plan = buildPlan(item)
            Task { await scheduler.submit(plan, priority: priority) }
        }
        scheduleSave()
    }

    func movePriorityUp(_ item: DownloadItem) {
        guard item.state == .queued else { return }
        mutate(item.id) { $0.priority = min(2, $0.priority + 1) }
        if let updated = items.first(where: { $0.id == item.id }) {
            let plan = buildPlan(updated)
            Task { await scheduler.submit(plan, priority: updated.priority) }
        }
    }

    func movePriorityDown(_ item: DownloadItem) {
        guard item.state == .queued else { return }
        mutate(item.id) { $0.priority = max(0, $0.priority - 1) }
        if let updated = items.first(where: { $0.id == item.id }) {
            let plan = buildPlan(updated)
            Task { await scheduler.submit(plan, priority: updated.priority) }
        }
    }

    // MARK: - Files

    func reveal(_ path: String?) {
        guard let path, FileManager.default.fileExists(atPath: path) else {
            showToast("The file is no longer on disk")
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func open(_ path: String?) {
        guard let path, FileManager.default.fileExists(atPath: path) else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    func copyPath(_ path: String?) {
        guard let path else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
        showToast("Path copied")
    }

    func copyCommandLine(for item: DownloadItem) {
        let plan = buildPlan(item)
        let command = plan.commandPreview()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
        showToast("yt-dlp command copied")
    }

    func copyLog(_ item: DownloadItem) {
        guard let log = item.errorLog else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(log, forType: .string)
        showToast("Log copied")
    }

    func openOutputFolder() {
        let url = settings.destinationURL
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }

    func chooseOutputFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Use this folder"
        panel.directoryURL = settings.destinationURL
        if panel.runModal() == .OK, let url = panel.url {
            settings.outputFolder = url.path
            updateDiskFree()
        }
    }

    func revealLogFile() {
        NSWorkspace.shared.open(AppPaths.logs)
    }

    func openLogFolder() { revealLogFile() }

    // MARK: - Search helpers

    var filteredQueue: [DownloadItem] {
        let query = queueSearch.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return items }
        return items.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.domain.localizedCaseInsensitiveContains(query)
        }
    }
}

// MARK: - Command preview (debug aid from the inspector)

extension DownloadPlan {
    func commandPreview() -> String {
        var parts: [String] = ["yt-dlp"]
        parts.append("--newline --no-colors --progress-template \"download:PROG %(progress)j\"")
        parts.append("-f \"\(selection)\"")
        if postAction != .audioOnly { parts.append("--merge-output-format \(container.rawValue)") }
        parts.append("-o \"\(destinationFolder.path)/\(filenameTemplate)\"")
        if postAction == .audioOnly { parts.append("-x --audio-format \(audioFormat.rawValue) --audio-quality \(audioBitrate)K") }
        if let trimStart, let trimEnd { parts.append("--download-sections \"*\(trimStart)-\(trimEnd)\"") }
        if !subtitleLangs.isEmpty { parts.append("--sub-langs \"\(subtitleLangs.joined(separator: ","))\" --convert-subs \(subtitleFormat.rawValue)") }
        if embedSubtitles { parts.append("--embed-subs") }
        if !sponsorBlock.isEmpty { parts.append("--sponsorblock-remove \(sponsorBlock.joined(separator: ","))") }
        if let bytes = rateLimitBps { parts.append("-r \(bytes / 1024)K") }
        parts.append("'\(url)'")
        return parts.joined(separator: " ")
    }
}
