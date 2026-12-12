import Foundation
import os

/// Keeps yt-dlp current without a new app build (SPEC §6.1).
///
/// A downloaded engine goes to `~/Library/Application Support/VidSink/engine/yt-dlp`.
/// `BinaryManager` uses that copy only when it is newer than the one in the app bundle,
/// so a later app update that carries a newer engine still wins.
enum EngineUpdater {
    private static let log = Logger(subsystem: "dev.vidsink.app.engine", category: "update")

    struct Release: Sendable, Equatable {
        var version: String
        var file: URL
    }

    enum UpdateError: LocalizedError, Equatable {
        case download(String)
        case notRunnable(String)
        case install(String)

        var errorDescription: String? {
            switch self {
            case .download(let reason): "The download did not finish. \(reason)"
            case .notRunnable(let reason): "The new engine did not run. \(reason)"
            case .install(let reason): "The new engine was not saved. \(reason)"
            }
        }
    }

    // MARK: - Locations

    /// The engine the person downloaded. Wins over the bundle only when it is newer.
    static var installedFile: URL { AppPaths.engine.appendingPathComponent("yt-dlp") }
    /// The engine that worked before the last update, kept for a rollback.
    static var backupFile: URL { AppPaths.engine.appendingPathComponent("yt-dlp.previous") }
    static var bundledFile: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("bin/yt-dlp")
    }

    static func repository(channel: String) -> String {
        channel == "nightly" ? "yt-dlp-nightly-builds" : "yt-dlp"
    }

    /// yt-dlp ships one universal build for Apple silicon and Intel.
    static func downloadURL(channel: String) -> URL {
        URL(string: "https://github.com/yt-dlp/\(repository(channel: channel))/releases/latest/download/yt-dlp_macos")!
    }

    /// Where the version alone is asked for. The answer is about 50 KB, not 37 MB.
    static func latestAPI(channel: String) -> URL {
        URL(string: "https://api.github.com/repos/yt-dlp/\(repository(channel: channel))/releases/latest")!
    }

    /// The tag of the latest release, read without downloading the build.
    static func latestVersion(channel: String) async throws -> String {
        var request = URLRequest(url: latestAPI(channel: channel))
        request.setValue("VidSink", forHTTPHeaderField: "User-Agent")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 20
        let config = URLSessionConfiguration.ephemeral
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw UpdateError.download("GitHub answered \(http.statusCode).")
            }
            guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = object["tag_name"] as? String,
                  let version = normalisedVersion(tag) else {
                throw UpdateError.download("GitHub sent no version.")
            }
            return version
        } catch let error as UpdateError {
            throw error
        } catch {
            throw UpdateError.download(error.localizedDescription)
        }
    }

    // MARK: - Versions

    /// `yt-dlp version 2026.12.11` and `2026.12.11.123456` both read as `2026.12.11[.123456]`.
    /// Nightly builds add the time, so more parts wins.
    static func normalisedVersion(_ text: String) -> String? {
        let first = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        var line = first.trimmingCharacters(in: .whitespaces)
        for prefix in ["yt-dlp version ", "yt-dlp "] where line.hasPrefix(prefix) {
            line.removeFirst(prefix.count)
        }
        guard let token = line.split(whereSeparator: { $0 == " " }).first.map(String.init) else { return nil }
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard !parts.isEmpty, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return nil }
        return token
    }

    /// True when `candidate` is a later build than `current`. A missing part counts as zero.
    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let lhs = candidate.split(separator: ".").map { Int($0) ?? 0 }
        let rhs = current.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(lhs.count, rhs.count) {
            let left = index < lhs.count ? lhs[index] : 0
            let right = index < rhs.count ? rhs[index] : 0
            if left != right { return left > right }
        }
        return false
    }

    /// The version a file reports, or nil when it is missing or does not run.
    static func version(of url: URL) -> String? {
        guard FileManager.default.isExecutableFile(atPath: url.path) else { return nil }
        let process = Process()
        process.executableURL = url
        process.arguments = ["--version"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            log.error("Cannot run \(url.lastPathComponent, privacy: .public)")
            return nil
        }
        // A broken build must not hold the app. The call returns in well under a second.
        let watchdog = DispatchWorkItem { [process] in
            if process.isRunning { process.terminate() }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 20, execute: watchdog)
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        watchdog.cancel()
        guard process.terminationStatus == 0 else { return nil }
        let text = String(data: data, encoding: .utf8) ?? ""
        return normalisedVersion(text)
    }

    // MARK: - Update

    /// Downloads the latest build and checks that it runs. Nothing is installed yet, so this
    /// is safe while downloads run. The caller removes `file` when it throws it away.
    static func fetch(channel: String) async throws -> Release {
        let staged = try await download(downloadURL(channel: channel))
        do {
            return Release(version: try verify(staged), file: staged)
        } catch {
            try? FileManager.default.removeItem(at: staged)
            throw error
        }
    }

    /// Keeps a fetched build when it is later than the engine in use.
    /// Returns the version that is now installed, or nil when there was nothing new.
    static func installIfNewer(_ release: Release) throws -> String? {
        defer { try? FileManager.default.removeItem(at: release.file) }
        let current = version(of: installedFile) ?? bundledFile.flatMap(version(of:)) ?? "0"
        guard isNewer(release.version, than: current) else { return nil }
        try install(release.file)
        return release.version
    }

    /// Asks GitHub for the latest version first, and downloads the build only when it is later
    /// than the engine in use. Nil means there was nothing to fetch, so the 37 MB is never
    /// spent on a start where the version already matches.
    static func fetchIfNewer(channel: String) async throws -> Release? {
        let current = version(of: installedFile) ?? bundledFile.flatMap(version(of:)) ?? "0"
        let latest = try await latestVersion(channel: channel)
        guard isNewer(latest, than: current) else { return nil }
        return try await fetch(channel: channel)
    }

    /// Download and install in one step, for the button in Settings.
    static func update(channel: String) async throws -> Release {
        let current = version(of: installedFile) ?? bundledFile.flatMap(version(of:)) ?? "0"
        guard let fetched = try await fetchIfNewer(channel: channel) else {
            return Release(version: current, file: installedFile)
        }
        if let installed = try installIfNewer(fetched) {
            return Release(version: installed, file: installedFile)
        }
        return Release(version: current, file: installedFile)
    }

    /// Throws away the downloaded engine, so the copy inside the app is used again.
    static func removeInstalled() {
        for file in [installedFile, backupFile] {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private static func download(_ url: URL) async throws -> URL {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 600
        config.httpAdditionalHeaders = ["User-Agent": "VidSink"]
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (temporary, response) = try await session.download(from: url)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw UpdateError.download("The site answered \(http.statusCode).")
            }
            // The system deletes its own file when this call returns.
            let target = FileManager.default.temporaryDirectory
                .appendingPathComponent("vidsink-yt-dlp-\(UUID().uuidString)")
            try FileManager.default.moveItem(at: temporary, to: target)
            return target
        } catch let error as UpdateError {
            throw error
        } catch {
            throw UpdateError.download(error.localizedDescription)
        }
    }

    /// Makes the file runnable and asks it for its version. An HTML error page fails here.
    private static func verify(_ file: URL) throws -> String {
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        guard let version = version(of: file) else {
            throw UpdateError.notRunnable("It did not answer with a version.")
        }
        return version
    }

    private static func install(_ file: URL) throws {
        AppPaths.prepareDirectories()
        do {
            if FileManager.default.isExecutableFile(atPath: installedFile.path) {
                try? FileManager.default.removeItem(at: backupFile)
                try FileManager.default.copyItem(at: installedFile, to: backupFile)
            }
            // Same volume, so the move is a rename: the old file is never half written.
            try? FileManager.default.removeItem(at: installedFile)
            try FileManager.default.moveItem(at: file, to: installedFile)
        } catch {
            throw UpdateError.install(error.localizedDescription)
        }
    }
}
