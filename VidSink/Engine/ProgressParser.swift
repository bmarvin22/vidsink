import Foundation

/// Turns yt-dlp progress output into events (SPEC §6.5).
struct ProgressParser: Sendable {
    private(set) var phase: DownloadPhase = .download
    private(set) var lastProgress: DownloadProgress?

    /// Parses one output line. Returns events the queue should forward.
    mutating func consume(line rawLine: String) -> [EngineEvent] {
        let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { return [] }
        var events: [EngineEvent] = []

        if line.hasPrefix("PROG ") {
            let json = String(line.dropFirst(5))
            if let progress = parseProgress(json) {
                lastProgress = progress
                events.append(.progress(progress))
            }
            return events
        }

        if line.hasPrefix("FILE ") {
            let path = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            if !path.isEmpty { events.append(.outputFile(path)) }
            return events
        }

        if let detected = Self.phase(forLine: line), detected != phase {
            phase = detected
            events.append(.phase(detected))
        }
        if Self.isNoise(line) { return events }
        events.append(.note(line))
        return events
    }

    func parseProgress(_ json: String) -> DownloadProgress? {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }

        let downloaded = int64(object["downloaded_bytes"])
        let total = int64(object["total_bytes"]) ?? int64(object["total_bytes_estimate"])
        let speed = double(object["speed"])
        let eta = double(object["eta"])
        let filename = object["filename"] as? String

        guard downloaded != nil || speed != nil || total != nil else { return nil }
        return DownloadProgress(
            bytesDownloaded: downloaded ?? 0,
            bytesTotal: total,
            speedBps: speed ?? 0,
            etaSeconds: eta,
            fragmentIndex: int(object["fragment_index"]),
            fragmentCount: int(object["fragment_count"]),
            filename: filename
        )
    }

    static func phase(forLine line: String) -> DownloadPhase? {
        if line.contains("[Merger]") { return .merge }
        if line.contains("[ExtractAudio]") || line.contains("[VideoConvertor]")
            || line.contains("[EmbedThumbnail]") || line.contains("[Metadata]")
            || line.hasPrefix("[ffmpeg]") {
            return .postprocess
        }
        if line.hasPrefix("[download]") || line.contains("[hlsnative]") { return .download }
        return nil
    }

    static func isNoise(_ line: String) -> Bool {
        if line.hasPrefix("[download]") { return true }
        if line.hasPrefix("[youtube]") && line.contains("Downloading") { return true }
        return false
    }

    private func int64(_ value: Any?) -> Int64? {
        if let number = value as? NSNumber { return number.int64Value }
        if let string = value as? String { return Int64(string) }
        return nil
    }

    private func int(_ value: Any?) -> Int? {
        if let number = value as? NSNumber { return number.intValue }
        if let string = value as? String { return Int(string) }
        return nil
    }

    private func double(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String { return Double(string) }
        return nil
    }
}
