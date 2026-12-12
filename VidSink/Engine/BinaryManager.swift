import Foundation
import os

/// Finds yt-dlp, ffmpeg, ffprobe and deno (SPEC §6.1).
enum BinaryManager {
    private static let log = Logger(subsystem: "dev.vidsink.app.engine", category: "binaries")

    static func resolve(ytDlpOverride: String, ffmpegOverride: String) -> Binaries {
        AppPaths.prepareDirectories()
        // A path set in Settings wins. Then the newer of the downloaded engine and the
        // bundled one, so an update never wins over a later app that carries a newer engine.
        let ytDlp = firstExecutable([ytDlpOverride])
            ?? preferredYtDlp(bundled: bundled("yt-dlp"), downloaded: EngineUpdater.installedFile.path)
            ?? firstExecutable([
                "/opt/homebrew/bin/yt-dlp",
                "/usr/local/bin/yt-dlp",
                "/usr/bin/yt-dlp"
            ])
            ?? Vector.bundledPath("yt-dlp")

        let ffmpeg = firstExecutable([
            ffmpegOverride,
            bundled("ffmpeg"),
            AppPaths.engine.appendingPathComponent("ffmpeg").path,
            "/opt/homebrew/bin/ffmpeg",
            "/usr/local/bin/ffmpeg"
        ]).map { URL(fileURLWithPath: $0) }

        let ffprobe = firstExecutable([
            ffmpeg.map { $0.deletingLastPathComponent().appendingPathComponent("ffprobe").path } ?? "",
            bundled("ffprobe"),
            "/opt/homebrew/bin/ffprobe",
            "/usr/local/bin/ffprobe"
        ]).map { URL(fileURLWithPath: $0) }

        let deno = firstExecutable([
            bundled("deno"),
            "/opt/homebrew/bin/deno",
            "/usr/local/bin/deno"
        ]).map { URL(fileURLWithPath: $0) }

        return Binaries(ytDlp: URL(fileURLWithPath: ytDlp), ffmpeg: ffmpeg, ffprobe: ffprobe, deno: deno)
    }

    static func toolVersion(_ url: URL?) -> String? {
        guard let url, FileManager.default.isExecutableFile(atPath: url.path) else { return nil }
        // ffmpeg and ffprobe want a single dash; yt-dlp and deno want two.
        let name = url.lastPathComponent
        let flag = (name.hasPrefix("ffmpeg") || name.hasPrefix("ffprobe")) ? "-version" : "--version"
        let process = Process()
        process.executableURL = url
        process.arguments = [flag]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            log.error("Cannot run \(url.lastPathComponent, privacy: .public)")
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        var text = String(data: data, encoding: .utf8)?
            .split(whereSeparator: \.isNewline).first.map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        for prefix in ["ffmpeg version ", "ffprobe version ", "yt-dlp version ", "deno "] where text.hasPrefix(prefix) {
            text.removeFirst(prefix.count)
        }
        if let copyright = text.range(of: " Copyright") { text = String(text[..<copyright.lowerBound]) }
        return text.isEmpty ? nil : text
    }

    static func isExecutable(_ path: String) -> Bool {
        FileManager.default.isExecutableFile(atPath: path)
    }

    private enum Vector {
        static func bundledPath(_ name: String) -> String {
            guard let resource = Bundle.main.resourceURL else { return "" }
            return resource.appendingPathComponent("bin/\(name)").path
        }
    }

    private static func bundled(_ name: String) -> String { Vector.bundledPath(name) }

    /// The installed engine and the bundled one are both kept. The later build runs.
    static func preferredYtDlp(bundled: String, downloaded: String) -> String? {
        let hasBundle = FileManager.default.isExecutableFile(atPath: bundled)
        let hasDownload = FileManager.default.isExecutableFile(atPath: downloaded)
        guard hasDownload else { return hasBundle ? bundled : nil }
        guard hasBundle else { return downloaded }
        let bundledVersion = EngineUpdater.version(of: URL(fileURLWithPath: bundled))
        let downloadedVersion = EngineUpdater.version(of: URL(fileURLWithPath: downloaded))
        guard let bundledVersion, let downloadedVersion else { return bundled }
        return EngineUpdater.isNewer(downloadedVersion, than: bundledVersion) ? downloaded : bundled
    }

    /// Where the engine in use came from, for the settings row.
    static func ytDlpSource(_ path: String) -> String {
        if path == EngineUpdater.installedFile.path { return "downloaded" }
        if path == Vector.bundledPath("yt-dlp") { return "inside the app" }
        return "from this Mac"
    }

    private static func firstExecutable(_ candidates: [String]) -> String? {
        candidates.first { !$0.isEmpty && FileManager.default.isExecutableFile(atPath: $0) }
    }
}
