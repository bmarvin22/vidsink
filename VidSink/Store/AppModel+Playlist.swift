import Foundation

/// One playlist add, kept only long enough for the toast to offer Undo.
struct PlaylistBatch: Sendable {
    var itemIDs: [UUID]
    var folderPath: String
}

// MARK: - Playlists (F-30): pick videos, name the folder, then queue them

extension AppModel {
    var playlistEntries: [PlaylistEntry] { probe?.entries ?? [] }

    var playlistSelectedEntries: [PlaylistEntry] {
        playlistEntries.filter { playlistSelection.contains($0.id) }
    }

    /// The folder name this playlist will use right now, cleaned for disk.
    var playlistFolderSafeName: String { PlaylistFolder.sanitize(playlistFolderName) }

    func openPlaylistPicker() {
        guard let probe, !playlistEntries.isEmpty else { return }
        if playlistSelection.isEmpty {
            playlistSelection = Set(playlistEntries.map(\.id))
        }
        if playlistFolderName.isEmpty {
            playlistFolderName = PlaylistFolder.sanitize(probe.playlistTitle ?? probe.displayTitle)
            // A fresh playlist starts from the choice on the main screen; a second look keeps
            // whatever the person picked in the sheet.
            playlistAudioOnly = preset.audioOnly
            playlistMaxHeight = preset.height
            playlistAudioFormat = preset.audioFormat
            playlistAudioBitrate = preset.audioBitrate
        }
        showPlaylistPicker = true
    }

    /// A playlist link opens its picker on its own: choosing videos is the next step, always.
    func autoOpenPlaylistPicker(for probe: MediaProbe) {
        guard probe.isPlaylist, !(probe.entries ?? []).isEmpty, !showPlaylistPicker else { return }
        let key = CanonicalURL.normalize(probe.webpageURL ?? urlText)
        guard autoOpenedPlaylistURL != key else { return }
        autoOpenedPlaylistURL = key
        openPlaylistPicker()
    }

    /// The `-f` expression and the label for the choice made in the picker.
    var playlistChoice: (selection: String, label: String) {
        if playlistAudioOnly {
            return ("bestaudio/best", "Audio")
        }
        if let height = playlistMaxHeight {
            return ("bv*[height<=\(height)]+ba/b[height<=\(height)]", "\(height)p")
        }
        return ("bv*+ba/b", "Best")
    }

    var playlistChoiceSummary: String {
        if playlistAudioOnly {
            return "\(playlistAudioFormat.title) \(playlistAudioBitrate) kbps"
        }
        return playlistMaxHeight.map { "\($0)p" } ?? "Best quality"
    }

    func togglePlaylistEntry(_ entry: PlaylistEntry) {
        if playlistSelection.contains(entry.id) {
            playlistSelection.remove(entry.id)
        } else {
            playlistSelection.insert(entry.id)
        }
    }

    func selectAllPlaylistEntries() {
        playlistSelection = Set(playlistEntries.map(\.id))
    }

    func clearPlaylistSelection() {
        playlistSelection = []
    }

    func resetPlaylistFolderName() {
        playlistFolderName = PlaylistFolder.sanitize(probe?.playlistTitle ?? probe?.displayTitle ?? "")
    }

    /// One queue item per chosen video, all inside one named folder.
    func confirmPlaylistSelection() {
        guard let probe else { return }
        let entries = playlistSelectedEntries
        guard !entries.isEmpty else {
            showToast("Pick at least one video", kind: .failure)
            return
        }

        let parent = URL(fileURLWithPath: settings.outputFolder, isDirectory: true)
        let name = PlaylistFolder.unique(PlaylistFolder.sanitize(playlistFolderName), in: parent)
        let folder = parent.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let choice = playlistChoice
        // One number width for the whole folder, so files sort even past the ninth video.
        let numberWidth = FilenameTemplate.playlistWidth(
            largestNumber: playlistEntries.compactMap(\.index).max() ?? entries.count
        )
        var created: [UUID] = []
        for entry in entries {
            let link = entry.url ?? entry.id
            var item = baseItem(url: link, title: entry.title ?? entry.id)
            item.duration = entry.duration
            item.thumbnailURL = entry.bestThumbnailURL?.absoluteString
            item.playlistTitle = name
            item.playlistIndex = entry.index
            item.playlistNumberWidth = numberWidth
            item.destinationFolder = folder.path
            item.formatSelection = choice.selection
            item.qualityLabel = choice.label
            item.preset.audioOnly = playlistAudioOnly
            item.preset.height = playlistMaxHeight
            item.preset.audioFormat = playlistAudioFormat
            item.preset.audioBitrate = playlistAudioBitrate
            item.headers = probe.webpageURL.map { ["Referer": $0] } ?? [:]
            submit(item)
            created.append(item.id)
        }

        lastPlaylistBatch = PlaylistBatch(itemIDs: created, folderPath: folder.path)
        showPlaylistPicker = false
        playlistSelection = []
        section = .queue
        showToast("Added \(entries.count) \(entries.count == 1 ? "video" : "videos") to \(name)",
                  kind: .success,
                  actionTitle: "Undo")
    }

    /// Takes back the whole batch: the queue rows, the files it wrote, and the folder it made.
    func undoPlaylistBatch() {
        guard let batch = lastPlaylistBatch else { return }
        lastPlaylistBatch = nil
        for id in batch.itemIDs {
            Task { await scheduler.cancel(id) }
            Task { await scheduler.remove(id) }
        }
        items.removeAll { batch.itemIDs.contains($0.id) }

        let fileManager = FileManager.default
        let folder = URL(fileURLWithPath: batch.folderPath, isDirectory: true)
        if let names = try? fileManager.contentsOfDirectory(atPath: batch.folderPath) {
            for name in names {
                try? fileManager.trashItem(at: folder.appendingPathComponent(name), resultingItemURL: nil)
            }
            if (try? fileManager.contentsOfDirectory(atPath: batch.folderPath))?.isEmpty == true {
                try? fileManager.removeItem(at: folder)
            }
        }
        library.removeAll { $0.path.hasPrefix(batch.folderPath + "/") }
        history.removeAll { ($0.destinationPath ?? "").hasPrefix(batch.folderPath + "/") }

        scheduleSave()
        updateDockBadge()
        showToast("Removed \(batch.itemIDs.count) \(batch.itemIDs.count == 1 ? "video" : "videos")")
    }

    /// "about 1.4 GB" for the videos chosen in the sheet, or an empty string.
    var playlistEstimateText: String {
        let bytes = PlaylistEstimate.bytes(
            durations: playlistSelectedEntries.map(\.duration),
            height: playlistAudioOnly ? nil : playlistMaxHeight,
            audioOnly: playlistAudioOnly,
            audioKbps: playlistAudioBitrate
        )
        let text = PlaylistEstimate.text(bytes)
        return text.isEmpty ? "" : "about \(text)"
    }

    /// The folder a finished file sits in, when that folder is inside the output folder.
    func folderName(for path: String) -> String? {
        let parent = URL(fileURLWithPath: path).deletingLastPathComponent().standardizedFileURL
        let root = URL(fileURLWithPath: settings.outputFolder).standardizedFileURL
        guard parent.path.hasPrefix(root.path + "/") else { return nil }
        return parent.lastPathComponent
    }

    /// Renames the playlist folder on disk and moves the finished files with it.
    func renamePlaylistFolder(from oldName: String, to rawName: String) {
        let parent = URL(fileURLWithPath: settings.outputFolder, isDirectory: true)
        let newName = PlaylistFolder.sanitize(rawName)
        guard newName != oldName else { return }
        let source = parent.appendingPathComponent(oldName, isDirectory: true)
        guard FileManager.default.fileExists(atPath: source.path) else {
            showToast("That folder was not found", kind: .failure)
            return
        }
        let target = parent.appendingPathComponent(newName, isDirectory: true)
        guard !FileManager.default.fileExists(atPath: target.path) else {
            showToast("A folder with that name is already there", kind: .failure)
            return
        }
        do {
            try FileManager.default.moveItem(at: source, to: target)
            library = library.map { entry in
                var entry = entry
                if entry.path.hasPrefix(source.path + "/") {
                    entry.path = target.path + entry.path.dropFirst(source.path.count)
                }
                return entry
            }
            items = items.map { item in
                var item = item
                if var path = item.outputPath, path.hasPrefix(source.path + "/") {
                    path = target.path + path.dropFirst(source.path.count)
                    item.outputPath = path
                }
                if var folder = item.destinationFolder, folder == source.path {
                    folder = target.path
                    item.destinationFolder = folder
                }
                if item.playlistTitle == oldName { item.playlistTitle = newName }
                return item
            }
            scheduleSave()
            showToast("Folder renamed to \(newName)", kind: .success)
        } catch {
            showToast("The folder could not be renamed", kind: .failure)
        }
    }
}
