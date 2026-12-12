import Foundation
import SwiftUI
import AppKit

// MARK: - Library and history

extension AppModel {
    var filteredLibrary: [LibraryItem] {
        var result = library
        switch libraryFilter {
        case .all: break
        case .video: result = result.filter { !$0.isAudio }
        case .audio: result = result.filter { $0.isAudio }
        case .favorites: result = result.filter { $0.isFavorite }
        }
        let query = librarySearch.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            result = result.filter {
                $0.title.localizedCaseInsensitiveContains(query)
                    || $0.sourceLabel.localizedCaseInsensitiveContains(query)
            }
        }
        switch librarySort {
        case .newest: result.sort { $0.dateAdded > $1.dateAdded }
        case .oldest: result.sort { $0.dateAdded < $1.dateAdded }
        case .title: result.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .size: result.sort { ($0.bytes ?? 0) > ($1.bytes ?? 0) }
        case .duration: result.sort { ($0.duration ?? 0) > ($1.duration ?? 0) }
        }
        return result
    }

    var filteredHistory: [HistoryRecord] {
        let query = historySearch.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return history }
        return history.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || ($0.extractor ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    var libraryTotalBytes: Int64 {
        library.reduce(0) { $0 + ($1.bytes ?? 0) }
    }

    var selectedLibraryItem: LibraryItem? {
        library.first { $0.id == selectedLibraryID }
    }

    func toggleFavorite(_ item: LibraryItem) {
        guard let index = library.firstIndex(where: { $0.id == item.id }) else { return }
        library[index].isFavorite.toggle()
        scheduleSave()
    }

    func deleteLibraryItem(_ item: LibraryItem, removeFile: Bool) {
        if removeFile, item.existsOnDisk {
            do {
                try FileManager.default.trashItem(at: item.fileURL, resultingItemURL: nil)
            } catch {
                showToast("Could not move the file to the trash", kind: .failure)
                return
            }
        }
        library.removeAll { $0.id == item.id }
        if selectedLibraryID == item.id { selectedLibraryID = nil }
        scheduleSave()
        showToast(removeFile ? "Moved to the trash" : "Removed from the library")
    }

    func redownload(_ item: LibraryItem) {
        enqueue(url: item.url)
        section = .downloads
    }

    func addHistoryToQueue(_ record: HistoryRecord) {
        enqueue(url: record.url)
        section = .downloads
    }

    /// Empties the record of every attempt. The files on disk stay where they are.
    func clearHistory() {
        guard !history.isEmpty else { return }
        history.removeAll()
        scheduleSave()
        showToast("History cleared", kind: .success)
    }

    func copySourceURL(_ url: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url, forType: .string)
        showToast("Source link copied")
    }

    // MARK: - Import and export (F-54)

    func exportHistoryCSV() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "vidsink-history.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        var rows = ["url,title,quality,size,status,date,destination"]
        let formatter = ISO8601DateFormatter()
        for record in history {
            let fields = [
                record.url,
                record.title,
                record.qualityLabel,
                record.bytes.map(String.init) ?? "",
                record.status.rawValue,
                formatter.string(from: record.finishedAt),
                record.destinationPath ?? ""
            ].map { field in
                "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            }
            rows.append(fields.joined(separator: ","))
        }
        do {
            try rows.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            showToast("History exported", kind: .success)
        } catch {
            showToast("Export failed", kind: .failure)
        }
    }

    func importURLs() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText, .commaSeparatedText]
        panel.allowsMultipleSelection = false
        panel.prompt = "Import"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        let urls = CanonicalURL.extractURLs(from: text)
        guard !urls.isEmpty else {
            showToast("No links in that file", kind: .failure)
            return
        }
        for link in urls { enqueue(url: link) }
        section = .queue
        showToast("Added \(urls.count) links", kind: .success)
    }

    // MARK: - Quick Look

    func quickLook(_ item: LibraryItem) {
        QuickLookController.shared.preview(item.fileURL)
    }

    func quickLookNext(offset: Int) {
        guard let current = selectedLibraryItem else { return }
        let list = filteredLibrary
        guard let index = list.firstIndex(where: { $0.id == current.id }) else { return }
        let next = (index + offset + list.count) % list.count
        selectedLibraryID = list[next].id
        QuickLookController.shared.preview(list[next].fileURL)
    }
}
