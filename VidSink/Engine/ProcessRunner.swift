import Foundation
import os

/// Runs a helper binary with an argv array, streams its output line by line, and can
/// pause, resume or stop it. No shell is involved anywhere.
final class ProcessRunner: @unchecked Sendable {
    struct Result: Sendable {
        var exitCode: Int32
        var output: String
        var wasCancelled: Bool
        var launchError: String?
    }

    private let lock = NSLock()
    private var process: Process?
    private var stoppedByUs = false
    private let log = Logger(subsystem: "dev.vidsink.app.engine", category: "process")

    var pid: pid_t? {
        lock.lock(); defer { lock.unlock() }
        return process?.processIdentifier
    }

    var isRunning: Bool {
        lock.lock(); defer { lock.unlock() }
        return process?.isRunning ?? false
    }

    var wasStopped: Bool {
        lock.lock(); defer { lock.unlock() }
        return stoppedByUs
    }

    /// Runs to completion. `onLine` is called on a private serial queue, in order.
    func run(executable: URL,
             arguments: [String],
             environment: [String: String]? = nil,
             workingDirectory: URL? = nil,
             timeout: TimeInterval? = nil,
             onLine: (@Sendable (String) -> Void)? = nil) async -> Result {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = workingDirectory
        if let environment {
            process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
        }
        process.standardInput = FileHandle.nullDevice

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        let collector = OutputCollector(onLine: onLine)
        outPipe.fileHandleForReading.readabilityHandler = { handle in
            collector.append(handle.availableData)
        }
        errPipe.fileHandleForReading.readabilityHandler = { handle in
            collector.append(handle.availableData)
        }

        return await withCheckedContinuation { continuation in
            let gate = ContinuationGate(continuation)

            process.terminationHandler = { [weak self] finished in
                outPipe.fileHandleForReading.readabilityHandler = nil
                errPipe.fileHandleForReading.readabilityHandler = nil
                // Drain what is buffered, but never wait on a pipe a grandchild still holds.
                let semaphore = DispatchSemaphore(value: 0)
                DispatchQueue.global(qos: .utility).async {
                    if let rest = try? outPipe.fileHandleForReading.readToEnd() { collector.append(rest) }
                    if let rest = try? errPipe.fileHandleForReading.readToEnd() { collector.append(rest) }
                    semaphore.signal()
                }
                _ = semaphore.wait(timeout: .now() + 0.4)
                collector.finish()
                let cancelled = self?.wasStopped ?? false
                if finished.terminationStatus != 0 {
                    self?.log.debug("Exit \(finished.terminationStatus) for \(executable.lastPathComponent, privacy: .public)")
                }
                gate.resume(Result(exitCode: finished.terminationStatus,
                                   output: collector.fullText,
                                   wasCancelled: cancelled,
                                   launchError: nil))
            }

            do {
                try process.run()
            } catch {
                self.log.error("Launch failed for \(executable.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
                gate.resume(Result(exitCode: -1, output: error.localizedDescription,
                                   wasCancelled: false, launchError: error.localizedDescription))
                return
            }

            self.store(process)

            if let timeout {
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(timeout))
                    guard let self, self.isRunning else { return }
                    self.log.info("Timeout after \(Int(timeout))s, stopping \(executable.lastPathComponent, privacy: .public)")
                    self.terminate(grace: 1)
                }
            }
        }
    }

    // MARK: - Signals

    func pause() {
        signal(SIGSTOP)
    }

    func resume() {
        signal(SIGCONT)
    }

    /// Asks the child to stop. yt-dlp finalises on SIGINT, so that is sent first.
    func terminate(grace: TimeInterval = 3) {
        markStopped()
        guard let running = currentProcess(), running.isRunning else { return }
        kill(running.processIdentifier, SIGINT)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(grace))
            guard let self, let still = self.currentProcess(), still.isRunning else { return }
            kill(still.processIdentifier, SIGTERM)
            try? await Task.sleep(for: .seconds(1))
            if still.isRunning {
                kill(still.processIdentifier, SIGKILL)
                self.killChildren(of: still.processIdentifier)
            }
        }
    }

    private func markStopped() {
        lock.lock()
        stoppedByUs = true
        lock.unlock()
    }

    private func store(_ process: Process) {
        lock.lock()
        self.process = process
        lock.unlock()
    }

    private func currentProcess() -> Process? {
        lock.lock()
        defer { lock.unlock() }
        return process
    }

    private func signal(_ number: Int32) {
        guard let running = currentProcess(), running.isRunning else { return }
        kill(running.processIdentifier, number)
    }

    /// Last resort for cancelled runs: terminate anything yt-dlp left behind (ffmpeg).
    private func killChildren(of parent: pid_t) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        task.arguments = ["-TERM", "-P", String(parent)]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try? task.run()
    }
}

// MARK: - One-shot continuation

private final class ContinuationGate<Value>: @unchecked Sendable {
    private var continuation: CheckedContinuation<Value, Never>?
    private let lock = NSLock()

    init(_ continuation: CheckedContinuation<Value, Never>) {
        self.continuation = continuation
    }

    func resume(_ value: Value) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: value)
    }
}

// MARK: - Line collection

private final class OutputCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var pending = Data()
    private var collected = Data()
    private let onLine: (@Sendable (String) -> Void)?
    private(set) var fullText = ""

    init(onLine: (@Sendable (String) -> Void)?) {
        self.onLine = onLine
    }

    func append(_ data: Data) {
        guard !data.isEmpty else { return }
        lock.lock()
        collected.append(data)
        pending.append(data)
        var lines: [String] = []
        while let index = pending.firstIndex(of: 0x0A) {
            let slice = pending[pending.startIndex..<index]
            lines.append(String(decoding: slice, as: UTF8.self))
            pending.removeSubrange(pending.startIndex...index)
        }
        let text = String(decoding: collected, as: UTF8.self)
        lock.unlock()
        fullText = text
        for line in lines { deliver(line) }
    }

    func finish() {
        lock.lock()
        let rest = pending
        pending.removeAll()
        let text = String(decoding: collected, as: UTF8.self)
        lock.unlock()
        fullText = text
        if !rest.isEmpty { deliver(String(decoding: rest, as: UTF8.self)) }
    }

    private func deliver(_ raw: String) {
        var line = raw
        while line.hasSuffix("\r") { line.removeLast() }
        line = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { return }
        onLine?(line)
    }
}
