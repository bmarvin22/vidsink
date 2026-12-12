import Foundation
import os

/// Everything that survives a relaunch.
struct PersistedState: Codable, Sendable {
    var items: [DownloadItem] = []
    var library: [LibraryItem] = []
    var history: [HistoryRecord] = []
}

/// Small JSON store beside the app's support folder. One writer, atomic replaces.
actor PersistedStore {
    private let fileURL: URL
    private let log = Logger(subsystem: "dev.vidsink.app.store", category: "persist")

    init(fileURL: URL = AppPaths.storeFile) {
        self.fileURL = fileURL
    }

    func load() -> PersistedState {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return PersistedState() }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(PersistedState.self, from: data)
        } catch {
            log.error("Load failed: \(error.localizedDescription, privacy: .public)")
            return PersistedState()
        }
    }

    func save(_ state: PersistedState) {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.withoutEscapingSlashes]
            let data = try encoder.encode(state)
            let temp = fileURL.appendingPathExtension("tmp")
            try data.write(to: temp, options: .atomic)
            _ = try FileManager.default.replaceItemAt(fileURL, withItemAt: temp)
        } catch {
            log.error("Save failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
