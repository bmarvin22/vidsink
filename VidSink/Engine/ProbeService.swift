import Foundation
import os

/// Metadata probe with a ten minute cache (SPEC §6.2).
actor ProbeService {
    private struct Entry {
        var storedAt: Date
        var probe: MediaProbe
    }

    private var memory: [String: Entry] = [:]
    private let log = Logger(subsystem: "dev.vidsink.app.engine", category: "probe")
    private let ttl: TimeInterval = 600

    func probe(_ request: ProbeRequest) async throws -> MediaProbe {
        let key = CanonicalURL.cacheKey(request.url)
        if let cached = memory[key], Date().timeIntervalSince(cached.storedAt) < ttl {
            return cached.probe
        }
        if let cached = loadFromDisk(key: key) {
            memory[key] = Entry(storedAt: Date(), probe: cached)
            return cached
        }

        do {
            let result = try await runProbe(request, flat: true)
            store(result, key: key)
            return result
        } catch let failure as EngineFailure {
            // Retry once with per-entry extraction: some links only expose formats that way.
            if failure.code == .unsupportedURL || failure.code == .noFormats || failure.code == .notFound {
                if let result = try? await runProbe(request, flat: false) {
                    store(result, key: key)
                    return result
                }
            }
            throw failure
        }
    }

    private func runProbe(_ request: ProbeRequest, flat: Bool) async throws -> MediaProbe {
        guard FileManager.default.isExecutableFile(atPath: request.binaries.ytDlp.path) else {
            throw EngineFailure(code: .engineMissing, message: EngineErrorCode.engineMissing.message,
                                detail: request.binaries.ytDlp.path)
        }

        let runner = ProcessRunner()
        let arguments = YtDlpCommandBuilder.probe(request, flat: flat)
        var mutable = request
        if mutable.timeout <= 0 { mutable.timeout = 25 }
        let result = await runner.run(executable: request.binaries.ytDlp,
                                      arguments: arguments,
                                      timeout: mutable.timeout)

        if let launchError = result.launchError {
            throw EngineFailure(code: .engineMissing, message: EngineErrorCode.engineMissing.message, detail: launchError)
        }
        if result.wasCancelled && result.exitCode != 0 {
            throw EngineFailure(code: .canceled, message: EngineErrorCode.canceled.message, detail: nil)
        }

        let output = extractJSON(from: result.output)
        if let data = output.data(using: .utf8),
           let probe = try? JSONDecoder().decode(MediaProbe.self, from: data) {
            if probe.formats?.isEmpty ?? true, probe.entries?.isEmpty ?? true, !probe.isLiveStream, result.exitCode != 0 {
                throw ErrorMapper.failure(log: result.output, exitCode: result.exitCode)
            }
            if (probe.formats?.isEmpty ?? true) && (probe.entries?.isEmpty ?? true) && !probe.isLiveStream {
                throw EngineFailure(code: .noFormats, message: EngineErrorCode.noFormats.message,
                                    detail: ErrorMapper.meaningfulLine(inLog: result.output))
            }
            return probe
        }

        if result.exitCode != 0 {
            throw ErrorMapper.failure(log: result.output, exitCode: result.exitCode)
        }
        throw EngineFailure(code: .noFormats, message: EngineErrorCode.noFormats.message,
                            detail: ErrorMapper.meaningfulLine(inLog: result.output))
    }

    /// yt-dlp with `-J` writes one JSON object; keep everything from the first brace.
    private func extractJSON(from output: String) -> String {
        guard let start = output.firstIndex(of: "{") else { return output }
        let candidate = String(output[start...])
        if let end = candidate.lastIndex(of: "}") {
            return String(candidate[...end])
        }
        return candidate
    }

    // MARK: - Cache

    private func diskURL(for key: String) -> URL {
        AppPaths.probeCache.appendingPathComponent("\(key).json")
    }

    private func loadFromDisk(key: String) -> MediaProbe? {
        let url = diskURL(for: key)
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let modified = attributes[.modificationDate] as? Date,
              Date().timeIntervalSince(modified) < ttl,
              let data = try? Data(contentsOf: url),
              let probe = try? JSONDecoder().decode(MediaProbe.self, from: data)
        else { return nil }
        return probe
    }

    private func store(_ probe: MediaProbe, key: String) {
        memory[key] = Entry(storedAt: Date(), probe: probe)
        try? FileManager.default.createDirectory(at: AppPaths.probeCache, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(probe) else { return }
        try? data.write(to: diskURL(for: key), options: .atomic)
    }

    func clearCache() {
        memory.removeAll()
        try? FileManager.default.removeItem(at: AppPaths.probeCache)
        try? FileManager.default.createDirectory(at: AppPaths.probeCache, withIntermediateDirectories: true)
    }
}
