import Foundation
import os

/// The ffmpeg step and the final move into the chosen folder (SPEC §6.8).
struct PostProcessor: Sendable {
    struct Conversion: Sendable {
        var url: URL
        var warning: EngineFailure?
    }

    let binaries: Binaries
    private var log: Logger { Logger(subsystem: "dev.vidsink.app.engine", category: "postprocess") }

    private static let audioExtensions: Set<String> = ["mp3", "m4a", "flac", "opus", "ogg", "aac", "wav"]
    private static let videoExtensions: Set<String> = ["mp4", "mkv", "webm", "mov", "m4v", "ts", "avi"]

    // MARK: - Conversion

    /// Applies the plan's post action. Never deletes the downloaded file on failure.
    func convert(_ source: URL, plan: DownloadPlan) async -> Conversion {
        let ext = source.pathExtension.lowercased()

        switch plan.postAction {
        case .off:
            return Conversion(url: source, warning: nil)

        case .audioOnly:
            if ext == plan.audioFormat.rawValue { return Conversion(url: source, warning: nil) }
            guard binaries.ffmpeg != nil else {
                return Conversion(url: source, warning: missingFfmpeg())
            }
            let target = replacement(source, ext: plan.audioFormat.rawValue)
            var args = ["-y", "-i", source.path]
            args += audioArguments(format: plan.audioFormat, bitrate: plan.audioBitrate)
            args.append(target.path)
            if let failure = await runFFmpeg(args) {
                return Conversion(url: source, warning: failure)
            }
            return Conversion(url: target, warning: nil)

        case .remuxMP4:
            if plan.subtitlesOnly { return Conversion(url: source, warning: nil) }
            if ext == "mp4" {
                // QuickTime cannot play VP9 inside MP4, so that case is converted rather than kept.
                if await isMacPlayableCodec(source) { return Conversion(url: source, warning: nil) }
                guard binaries.ffmpeg != nil else {
                    return Conversion(url: source, warning: missingFfmpeg())
                }
                // A transcode cannot write over the file it reads, so it lands beside it first.
                let target = replacement(source, ext: "mp4")
                let stagedFile = staged(source, ext: "mp4")
                let converted = await transcode(source, to: stagedFile, hardware: plan.hardwareEncode)
                if let warning = converted.warning { return Conversion(url: source, warning: warning) }
                return adopt(stagedFile, as: target, removing: source)
            }
            guard binaries.ffmpeg != nil else {
                return Conversion(url: source, warning: missingFfmpeg())
            }
            let target = replacement(source, ext: "mp4")
            let remux = ["-y", "-i", source.path, "-c", "copy", "-movflags", "+faststart", target.path]
            if await runFFmpeg(remux) == nil {
                return Conversion(url: target, warning: nil)
            }
            // Codecs that MP4 cannot hold (VP9, AV1 in some profiles) need a re-encode.
            let converted = await transcode(source, to: target, hardware: plan.hardwareEncode)
            if let failure = converted.warning {
                // Keep the merged file; report the conversion problem.
                return Conversion(url: source, warning: failure)
            }
            return converted

        case .convertMP4:
            guard binaries.ffmpeg != nil else {
                return Conversion(url: source, warning: missingFfmpeg())
            }
            if ext == "mp4" && !plan.hardwareEncode {
                return Conversion(url: source, warning: nil)
            }
            let target = replacement(source, ext: "mp4")
            guard target.path != source.path else {
                let stagedFile = staged(source, ext: "mp4")
                let converted = await transcode(source, to: stagedFile, hardware: plan.hardwareEncode)
                if let warning = converted.warning { return Conversion(url: source, warning: warning) }
                return adopt(stagedFile, as: target, removing: source)
            }
            return await transcode(source, to: target, hardware: plan.hardwareEncode)
        }
    }

    /// True when the file's video codec opens in QuickTime: H.264, HEVC, AV1 or MPEG-4.
    /// With no ffprobe to ask, keep the file and trust the format selection.
    private func isMacPlayableCodec(_ source: URL) async -> Bool {
        guard let ffprobe = binaries.ffprobe else { return true }
        let runner = ProcessRunner()
        let result = await runner.run(executable: ffprobe, arguments: [
            "-v", "error", "-select_streams", "v:0",
            "-show_entries", "stream=codec_name", "-of", "csv=p=0", source.path
        ], timeout: 20)
        let codec = result.output.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !codec.isEmpty else { return true }
        return ["h264", "hevc", "av1", "mpeg4"].contains(codec)
    }

    private func transcode(_ source: URL, to target: URL, hardware: Bool) async -> Conversion {
        var args = ["-y", "-i", source.path]
        if hardware {
            args += ["-c:v", "h264_videotoolbox", "-b:v", "8M", "-c:a", "aac", "-b:a", "192k"]
        } else {
            args += ["-c:v", "libx264", "-crf", "20", "-preset", "medium", "-c:a", "aac", "-b:a", "192k"]
        }
        args += ["-movflags", "+faststart", target.path]
        if let failure = await runFFmpeg(args) {
            return Conversion(url: source, warning: failure)
        }
        return Conversion(url: target, warning: nil)
    }

    private func audioArguments(format: AudioFormat, bitrate: Int) -> [String] {
        let rate = String(max(64, min(320, bitrate))) + "k"
        switch format {
        case .mp3: return ["-vn", "-c:a", "libmp3lame", "-b:a", rate]
        case .m4a: return ["-vn", "-c:a", "aac", "-b:a", rate, "-movflags", "+faststart"]
        case .flac: return ["-vn", "-c:a", "flac"]
        case .opus: return ["-vn", "-c:a", "libopus", "-b:a", rate]
        }
    }

    /// The finished name: the video's own title, with the new extension.
    private func replacement(_ source: URL, ext: String) -> URL {
        source.deletingLastPathComponent()
            .appendingPathComponent(source.deletingPathExtension().lastPathComponent)
            .appendingPathExtension(ext)
    }

    /// A working name beside the source, used while a transcode runs.
    private func staged(_ source: URL, ext: String) -> URL {
        source.deletingLastPathComponent()
            .appendingPathComponent("\(source.deletingPathExtension().lastPathComponent)-converting")
            .appendingPathExtension(ext)
    }

    /// Puts a finished conversion on its own name and drops what came before it.
    private func adopt(_ staged: URL, as target: URL, removing source: URL) -> Conversion {
        let manager = FileManager.default
        try? manager.removeItem(at: target)
        do {
            try manager.moveItem(at: staged, to: target)
        } catch {
            return Conversion(url: source, warning: EngineFailure(code: .postprocessFailed,
                                                                  message: "The converted file could not be renamed"))
        }
        if source.path != target.path { try? manager.removeItem(at: source) }
        return Conversion(url: target, warning: nil)
    }

    /// Runs ffmpeg. Returns nil on success, a failure to report otherwise.
    private func runFFmpeg(_ arguments: [String]) async -> EngineFailure? {
        guard let ffmpeg = binaries.ffmpeg else { return missingFfmpeg() }
        let runner = ProcessRunner()
        let result = await runner.run(executable: ffmpeg, arguments: arguments)
        guard result.exitCode == 0 else {
            log.error("ffmpeg exited \(result.exitCode): \(ErrorMapper.meaningfulLine(inLog: result.output) ?? "", privacy: .public)")
            return EngineFailure(code: .postprocessFailed,
                                 message: EngineErrorCode.postprocessFailed.message,
                                 detail: ErrorMapper.meaningfulLine(inLog: result.output))
        }
        return nil
    }

    private func missingFfmpeg() -> EngineFailure {
        EngineFailure(code: .postprocessFailed,
                      message: "ffmpeg is missing, so the file was kept as downloaded",
                      detail: "Install ffmpeg or set its path in Settings › Advanced")
    }

    // MARK: - Moving into place

    /// The destination for a produced file, keeping playlist folders and never overwriting.
    func destinationURL(for source: URL, plan: DownloadPlan, root: URL) -> URL {
        let relativePath: String
        if root.path.isEmpty || plan.destinationFolder.path.isEmpty {
            relativePath = source.lastPathComponent
        } else if source.path.hasPrefix(root.path + "/") {
            relativePath = String(source.path.dropFirst(root.path.count + 1))
        } else {
            relativePath = source.lastPathComponent
        }
        let target = plan.destinationFolder.appendingPathComponent(relativePath)
        return Self.uniqueURL(for: target)
    }

    /// Moves a file, creating folders as needed. Falls back to copy across volumes.
    @discardableResult
    func move(_ source: URL, to target: URL) throws -> URL {
        let folder = target.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            try FileManager.default.moveItem(at: source, to: target)
        } catch {
            do {
                try FileManager.default.copyItem(at: source, to: target)
                try? FileManager.default.removeItem(at: source)
            } catch {
                throw error
            }
        }
        return target
    }

    static func uniqueURL(for url: URL) -> URL {
        let manager = FileManager.default
        guard manager.fileExists(atPath: url.path) else { return url }
        let folder = url.deletingLastPathComponent()
        let base = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        var index = 2
        while index < 999 {
            let candidateName = ext.isEmpty ? "\(base) (\(index))" : "\(base) (\(index)).\(ext)"
            let candidate = folder.appendingPathComponent(candidateName)
            if !manager.fileExists(atPath: candidate.path) { return candidate }
            index += 1
        }
        return folder.appendingPathComponent("\(base)-\(UUID().uuidString.prefix(4)).\(ext)")
    }

    // MARK: - Housekeeping

    /// Deletes empty subtitle files that some extractors leave behind (SPEC §6.7).
    func removeEmptySubtitles(in folder: URL) {
        guard let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey]) else { return }
        for case let url as URL in enumerator {
            guard ["srt", "vtt", "ass"].contains(url.pathExtension.lowercased()) else { continue }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if size == 0 { try? FileManager.default.removeItem(at: url) }
        }
    }

    /// Files yt-dlp left in the temp folder, primary media first.
    func producedFiles(in folder: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(at: folder,
                                                              includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey])
        else { return [] }
        var media: [URL] = []
        var subtitles: [URL] = []
        for case let url as URL in enumerator {
            let ext = url.pathExtension.lowercased()
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard values?.isRegularFile == true else { continue }
            guard (values?.fileSize ?? 0) > 0 else { continue }
            if Self.videoExtensions.contains(ext) || Self.audioExtensions.contains(ext) {
                media.append(url)
            } else if ["srt", "vtt", "ass"].contains(ext) {
                subtitles.append(url)
            }
        }
        media.sort { size($0) > size($1) }
        return media + subtitles
    }

    func size(_ url: URL) -> Int64 {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
    }
}
