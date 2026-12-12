import Foundation

/// Builds yt-dlp argv arrays (SPEC §6.2, §6.4, Appendix A). Values are never shell-interpolated.
enum YtDlpCommandBuilder {
    // MARK: - Probe

    /// `flat` keeps playlists cheap: one request, no per-entry extraction.
    static func probe(_ request: ProbeRequest, flat: Bool = true) -> [String] {
        var args = base(request.binaries)
        args += ["-J", "--no-warnings", "--no-colors", "--socket-timeout", "15", "--retries", "2"]
        args.append(flat ? "--flat-playlist" : "--no-playlist")
        args += access(request.cookiesFile, request.cookiesFromBrowser, request.proxy, request.extractorArgs, request.jsRuntime)
        args.append(request.url)
        return args
    }

    // MARK: - Download

    static func download(_ plan: DownloadPlan) -> [String] {
        var args = base(plan.binaries)
        args += ["--newline", "--no-colors", "--no-warnings"]
        args += ["--progress-template", "download:PROG %(progress)j"]
        // `--print` implies --quiet; --no-quiet keeps the PROG lines coming.
        args += ["--no-simulate", "--print", "after_move:FILE %(filepath)s", "--no-quiet"]
        args += ["--socket-timeout", "15"]
        args += ["--retries", String(max(0, plan.retries)), "--fragment-retries", String(max(0, plan.retries))]
        args += ["--concurrent-fragments", String(max(1, plan.fragmentConcurrency))]
        // YouTube sends a throttled stream to some requests. Below this rate yt-dlp asks for
        // fresh links and starts again, instead of waiting on a stream that never speeds up.
        args += ["--throttled-rate", "100K"]
        args += ["--trim-filenames", "200"]

        // Format selection.
        if plan.postAction == .audioOnly {
            args += ["-f", plan.selection.isEmpty ? "bestaudio/best" : plan.selection]
            args += ["-x", "--audio-format", plan.audioFormat.rawValue,
                     "--audio-quality", "\(max(64, min(320, plan.audioBitrate)))K"]
        } else {
            args += ["-f", plan.selection.isEmpty ? "bv*+ba/b" : plan.selection]
            if !plan.subtitlesOnly {
                args += ["--merge-output-format", plan.container.rawValue]
            }
        }

        if plan.subtitlesOnly {
            args += ["--skip-download", "--write-subs"]
        }

        // Output location: our temp folder first, the destination only after success.
        args += ["--paths", "temp:\(plan.tempDirectory.path)"]
        args += ["-o", outputTemplate(plan)]

        // Subtitles: embed, or write sidecars. Never both, so a finished file is not duplicated.
        if !plan.subtitleLangs.isEmpty {
            let langs = plan.subtitleLangs.joined(separator: ",")
            args += ["--sub-langs", langs]
            let canEmbed = plan.embedSubtitles && !plan.subtitlesOnly && plan.container != .webm
            if canEmbed {
                args += ["--embed-subs"]
            } else {
                args += ["--write-subs", "--convert-subs", plan.subtitleFormat.rawValue]
            }
            // Auto captions must be downloaded before they can be embedded, so this is not
            // limited to the sidecar case.
            if plan.includeAutoCaptions { args += ["--write-auto-subs"] }
        }

        // Metadata and artwork.
        if plan.embedThumbnail {
            args += ["--write-thumbnail", "--convert-thumbnails", "jpg"]
            if !plan.subtitlesOnly && plan.postAction != .audioOnly {
                args += ["--embed-thumbnail"]
            }
        }
        if plan.embedMetadata && !plan.subtitlesOnly { args += ["--embed-metadata"] }
        if plan.embedChapters && !plan.subtitlesOnly { args += ["--embed-chapters"] }
        if !plan.sponsorBlock.isEmpty {
            args += ["--sponsorblock-remove", plan.sponsorBlock.joined(separator: ",")]
        }

        // Trim.
        if let start = plan.trimStart, let end = plan.trimEnd {
            args += ["--download-sections", "*\(start)-\(end)"]
            if plan.keyframeAccurate { args += ["--force-keyframes-at-cuts"] }
        }

        // Playlists. One link means one item unless the user picked a range.
        if let items = plan.playlistItems, !items.isEmpty {
            args += ["--playlist-items", items]
        } else {
            args += ["--no-playlist"]
        }

        // Live.
        if plan.isLive {
            args += ["--live-from-start", "--hls-use-mpegts", "--wait-for-video", "10"]
        }

        // Resume inside our temp folder.
        args += ["--continue", "--no-mtime"]

        args += access(plan.cookiesFile, plan.cookiesFromBrowser, plan.proxy, plan.extractorArgs, plan.jsRuntime)

        if plan.rateLimitBps != nil || !plan.headers.isEmpty {
            for (key, value) in plan.headers.sorted(by: { $0.key < $1.key }) {
                args += ["--add-header", "\(key):\(value)"]
            }
            if let rate = plan.rateLimitBps, rate > 0 {
                let kilobytes = max(1, rate / 1024)
                args += ["-r", "\(kilobytes)K"]
            }
        }

        // Custom arguments last so they can override the defaults above.
        args += plan.customArgs
        args.append(plan.url)
        return args
    }

    // MARK: - Output naming

    /// Absolute template. Playlists get a folder when the setting asks for one.
    static func outputTemplate(_ plan: DownloadPlan) -> String {
        let folder = plan.tempDirectory.path
        return "\(folder)/\(playlistPrefix(plan))\(userTemplate(plan))"
    }

    static func destinationTemplate(_ plan: DownloadPlan) -> String {
        "\(plan.destinationFolder.path)/\(playlistPrefix(plan))\(userTemplate(plan))"
    }

    private static func userTemplate(_ plan: DownloadPlan) -> String {
        plan.filenameTemplate.isEmpty ? "%(title)s.%(ext)s" : plan.filenameTemplate
    }

    /// "%(playlist_title)s/07 - " for a playlist run: folder first, then the number.
    /// An entry added on its own already carries its number in `filenameTemplate`.
    private static func playlistPrefix(_ plan: DownloadPlan) -> String {
        guard let items = plan.playlistItems else { return "" }
        let folder = plan.playlistSubfolder ? "%(playlist_title)s/" : ""
        // The folder stays when the numbering is off: they are separate choices.
        guard plan.numberPlaylistFiles else { return folder }
        return folder + FilenameTemplate.playlistIndexToken(range: items)
    }

    // MARK: - Shared pieces

    private static func base(_ binaries: Binaries) -> [String] {
        var args = ["--ignore-config"]
        if let ffmpeg = binaries.ffmpeg {
            args += ["--ffmpeg-location", ffmpeg.deletingLastPathComponent().path]
        }
        if let deno = binaries.deno {
            args += ["--js-runtimes", "deno:\(deno.path)"]
        }
        return args
    }

    private static func access(_ cookiesFile: URL?,
                               _ browser: String?,
                               _ proxy: String?,
                               _ extractorArgs: String?,
                               _ jsRuntime: URL?) -> [String] {
        var args: [String] = []
        if let cookiesFile, FileManager.default.fileExists(atPath: cookiesFile.path) {
            args += ["--cookies", cookiesFile.path]
        } else if let browser, !browser.isEmpty {
            args += ["--cookies-from-browser", browser]
        }
        if let proxy, !proxy.isEmpty { args += ["--proxy", proxy] }
        if let extractorArgs, !extractorArgs.isEmpty { args += ["--extractor-args", extractorArgs] }
        return args
    }
}
