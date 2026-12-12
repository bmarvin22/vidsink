import Foundation
import os

/// Drives yt-dlp and ffmpeg for one item at a time. All runs are tracked so the queue can
/// pause, resume and cancel them (SPEC §6.6).
actor DownloadEngine: DownloadEngineProtocol {
    private var binaries: Binaries
    private let probeService = ProbeService()
    private var runs: [UUID: Run] = [:]
    private let log = Logger(subsystem: "dev.vidsink.app.engine", category: "download")

    /// State for one active download.
    private final class Run: @unchecked Sendable {
        let runner = ProcessRunner()
        let continuation: AsyncStream<EngineEvent>.Continuation
        private let lock = NSLock()
        private var _cancelled = false
        private var _diskFull = false

        init(continuation: AsyncStream<EngineEvent>.Continuation) {
            self.continuation = continuation
        }

        var cancelled: Bool {
            get { lock.lock(); defer { lock.unlock() }; return _cancelled }
            set { lock.lock(); _cancelled = newValue; lock.unlock() }
        }

        var diskFull: Bool {
            get { lock.lock(); defer { lock.unlock() }; return _diskFull }
            set { lock.lock(); _diskFull = newValue; lock.unlock() }
        }
    }

    /// Receives yt-dlp lines and turns them into events. One per run, used from one queue.
    private final class Console: @unchecked Sendable {
        private var parser = ProgressParser()
        private let lock = NSLock()
        private var printed: [String] = []
        private var recent: [String] = []

        func consume(_ line: String) -> [EngineEvent] {
            lock.lock()
            let events = parser.consume(line: line)
            lock.unlock()
            var forwarded: [EngineEvent] = []
            for event in events {
                if case .outputFile(let path) = event {
                    lock.lock(); printed.append(path); lock.unlock()
                } else {
                    forwarded.append(event)
                }
            }
            lock.lock()
            recent.append(line)
            if recent.count > 100 { recent.removeFirst(recent.count - 100) }
            lock.unlock()
            return forwarded
        }

        var printedFiles: [String] {
            lock.lock(); defer { lock.unlock() }
            return printed
        }

        var tail: String {
            lock.lock(); defer { lock.unlock() }
            return recent.suffix(100).joined(separator: "\n")
        }
    }

    init(binaries: Binaries) {
        self.binaries = binaries
    }

    func updateBinaries(_ binaries: Binaries) {
        self.binaries = binaries
    }

    func version() async -> String? {
        let runner = ProcessRunner()
        let result = await runner.run(executable: binaries.ytDlp, arguments: ["--version"], timeout: 10)
        return result.exitCode == 0
            ? result.output.split(whereSeparator: \.isNewline).first.map(String.init)
            : nil
    }

    // MARK: - Probe

    func probe(_ request: ProbeRequest) async throws -> MediaProbe {
        try await probeService.probe(request)
    }

    func clearProbeCache() async {
        await probeService.clearCache()
    }

    // MARK: - Start

    nonisolated func start(_ plan: DownloadPlan) -> AsyncStream<EngineEvent> {
        let (stream, continuation) = AsyncStream<EngineEvent>.makeStream(bufferingPolicy: .bufferingNewest(512))
        Task { await self.begin(plan, continuation) }
        return stream
    }

    private func begin(_ plan: DownloadPlan, _ continuation: AsyncStream<EngineEvent>.Continuation) {
        let run = Run(continuation: continuation)
        runs[plan.itemID] = run
        Task { await self.perform(plan, run) }
    }

    // MARK: - Controls

    nonisolated func pause(itemID: UUID) {
        Task { await self.pauseInternal(itemID) }
    }

    nonisolated func resume(itemID: UUID) {
        Task { await self.resumeInternal(itemID) }
    }

    nonisolated func cancel(itemID: UUID) {
        Task { await self.cancelInternal(itemID) }
    }

    nonisolated func cancelAll() {
        Task { await self.cancelAllInternal() }
    }

    private func pauseInternal(_ itemID: UUID) {
        runs[itemID]?.runner.pause()
    }

    private func resumeInternal(_ itemID: UUID) {
        runs[itemID]?.runner.resume()
    }

    private func cancelInternal(_ itemID: UUID) {
        guard let run = runs[itemID] else { return }
        run.cancelled = true
        run.runner.terminate(grace: 2)
    }

    private func cancelAllInternal() {
        for (_, run) in runs {
            run.cancelled = true
            run.runner.terminate(grace: 2)
        }
    }

    // MARK: - Pipeline

    private func perform(_ plan: DownloadPlan, _ run: Run) async {
        let folder = plan.tempDirectory
        let continuation = run.continuation
        defer {
            runs[plan.itemID] = nil
            continuation.finish()
        }

        guard FileManager.default.isExecutableFile(atPath: plan.binaries.ytDlp.path) else {
            continuation.yield(.failed(EngineFailure(code: .engineMissing,
                                                     message: EngineErrorCode.engineMissing.message,
                                                     detail: plan.binaries.ytDlp.path)))
            return
        }

        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        continuation.yield(.started)
        continuation.yield(.phase(.download))

        let console = Console()
        let watchdog = startDiskWatchdog(folder: folder, run: run)

        let args = YtDlpCommandBuilder.download(plan)
        log.info("yt-dlp \(args.count) args for \(plan.itemID.uuidString, privacy: .public)")
        let result = await run.runner.run(executable: plan.binaries.ytDlp,
                                          arguments: args,
                                          workingDirectory: folder) { line in
            for event in console.consume(line) {
                continuation.yield(event)
            }
        }
        watchdog.cancel()

        if run.diskFull {
            cleanTemp(folder)
            continuation.yield(.failed(EngineFailure(code: .diskFull,
                                                     message: EngineErrorCode.diskFull.message,
                                                     detail: nil)))
            return
        }

        if run.cancelled || result.wasCancelled {
            cleanTemp(folder)
            continuation.yield(.failed(EngineFailure(code: .canceled,
                                                     message: EngineErrorCode.canceled.message,
                                                     detail: nil)))
            return
        }

        if let launchError = result.launchError {
            continuation.yield(.failed(EngineFailure(code: .engineMissing,
                                                     message: EngineErrorCode.engineMissing.message,
                                                     detail: launchError)))
            return
        }

        if result.exitCode != 0 {
            let failure = ErrorMapper.failure(log: console.tail + "\n" + result.output, exitCode: result.exitCode)
            log.error("Download failed: \(failure.code.rawValue, privacy: .public)")
            continuation.yield(.failed(failure))
            return
        }

        // Everything below runs after the network part finished.
        continuation.yield(.phase(.postprocess))
        let processor = PostProcessor(binaries: plan.binaries)
        processor.removeEmptySubtitles(in: folder)

        var files = processor.producedFiles(in: folder)
        if files.isEmpty {
            for path in console.printedFiles {
                let url = URL(fileURLWithPath: path)
                if FileManager.default.fileExists(atPath: url.path) { files.append(url) }
            }
        }
        guard !files.isEmpty else {
            continuation.yield(.failed(EngineFailure(code: .unknown,
                                                     message: EngineErrorCode.unknown.message,
                                                     detail: "yt-dlp finished but wrote no file")))
            return
        }

        continuation.yield(.phase(.move))
        var primaryPath: String?
        var warning: EngineFailure?

        for (index, file) in files.enumerated() {
            let isPrimary = index == 0 && !isSubtitle(file)
            var working = file
            if isPrimary {
                let conversion = await processor.convert(file, plan: plan)
                working = conversion.url
                if let problem = conversion.warning { warning = problem }
            }
            do {
                let target = processor.destinationURL(for: working, plan: plan, root: folder)
                let moved = try processor.move(working, to: target)
                if isPrimary {
                    primaryPath = moved.path
                    if working != file, keepOriginal {
                        _ = try? processor.move(file, to: originalCopyURL(for: moved))
                    }
                }
            } catch {
                log.error("Move failed: \(error.localizedDescription, privacy: .public)")
                continuation.yield(.failed(EngineFailure(code: .permissionDenied,
                                                         message: EngineErrorCode.permissionDenied.message,
                                                         detail: error.localizedDescription)))
                return
            }
        }

        cleanTemp(folder)

        if let warning {
            log.notice("Postprocessing warning: \(warning.code.rawValue, privacy: .public)")
        }
        if let primaryPath {
            continuation.yield(.outputFile(primaryPath))
        }
        continuation.yield(.finished)
    }

    // MARK: - Helpers

    private var keepOriginal: Bool {
        UserDefaults.standard.object(forKey: "vidsink.post.keepOriginal") as? Bool ?? false
    }

    private func originalCopyURL(for moved: URL) -> URL {
        let folder = moved.deletingLastPathComponent().appendingPathComponent("originals", isDirectory: true)
        return PostProcessor.uniqueURL(for: folder.appendingPathComponent(moved.lastPathComponent))
    }

    private func isSubtitle(_ url: URL) -> Bool {
        ["srt", "vtt", "ass"].contains(url.pathExtension.lowercased())
    }

    private func cleanTemp(_ folder: URL) {
        try? FileManager.default.removeItem(at: folder)
    }

    private func startDiskWatchdog(folder: URL, run: Run) -> Task<Void, Never> {
        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                guard !Task.isCancelled else { return }
                if let free = AppPaths.freeSpace(at: folder), free < 1_000_000_000 {
                    run.diskFull = true
                    run.runner.terminate(grace: 2)
                    return
                }
            }
        }
    }
}
