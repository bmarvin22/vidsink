import Foundation

/// Builds the quality choices shown on the main screen and the `-f` string for each (SPEC §6.3).
/// Formats are chosen from the probe itself, so the pill, the label and the file agree.
enum FormatSelector {
    struct Context: Sendable {
        var maxHeight: Int = 2160
        var preferCodec: CodecPreference = .any
        var preferHDR: Bool = true
        var container: VideoContainer = .mp4
        var audioFormat: AudioFormat = .mp3
        var audioBitrate: Int = 192
    }

    /// Standard heights, highest first, plus Audio. Only heights the site offers are kept (SPEC §3.2).
    static func options(for probe: MediaProbe, context: Context = Context()) -> [QualityOption] {
        var result: [QualityOption] = []
        let cap = min(context.maxHeight, 4320)
        // Very low renditions only clutter the row; keep the top six the site really offers.
        var heights = probe.availableHeights.filter { $0 <= cap && $0 >= 240 }
        if heights.count > 6 { heights = Array(heights.prefix(6)) }
        let bestHeight = heights.first

        if !heights.isEmpty {
            result.append(QualityOption(
                id: "best",
                kind: .best,
                label: "Best",
                detail: bestHeight.map { label(for: $0, probe: probe) },
                height: bestHeight,
                estimatedBytes: estimatedBytes(probe: probe, height: bestHeight, context: context),
                formatSelection: selection(height: bestHeight, probe: probe, context: context),
                badges: badges(probe: probe, height: bestHeight, context: context),
                tierLabel: bestHeight.map { label(for: $0, probe: probe) }
            ))
        }

        for height in heights where height != bestHeight {
            result.append(QualityOption(
                id: "video-\(height)",
                kind: .video,
                label: label(for: height, probe: probe),
                detail: fpsLabel(probe: probe, height: height),
                height: height,
                estimatedBytes: estimatedBytes(probe: probe, height: height, context: context),
                formatSelection: selection(height: height, probe: probe, context: context),
                badges: badges(probe: probe, height: height, context: context),
                tierLabel: label(for: height, probe: probe)
            ))
        }

        let audioBytes = estimatedAudioBytes(probe: probe, kbps: context.audioBitrate)
        result.append(QualityOption(
            id: "audio",
            kind: .audio,
            label: "Audio",
            detail: context.audioFormat.title,
            height: nil,
            estimatedBytes: audioBytes,
            formatSelection: audioSelection,
            badges: [],
            tierLabel: "Audio"
        ))

        // A playlist probe lists entries, not formats, so it still needs a video choice.
        if heights.isEmpty || result.isEmpty {
            result.insert(QualityOption(
                id: "best",
                kind: .best,
                label: "Best",
                detail: heights.isEmpty ? "Every video" : nil,
                height: nil,
                estimatedBytes: nil,
                formatSelection: "bv*+ba/b",
                badges: []
            ), at: 0)
        }
        return result
    }

    /// Audio only. A video with several languages keeps the recorded one as "original", and
    /// the rest are dubs, so ask for that track first, then for the track the site calls the
    /// language of the video, then for plain best audio.
    static let audioSelection = "bestaudio[format_note*=original]/bestaudio[language_preference>0]/bestaudio/best"

    /// The exact format pair for one height, with an expression as a safety net.
    static func selection(height: Int?, probe: MediaProbe, context: Context) -> String {
        guard let height else { return "bv*+ba/b" }
        let fallback = "bv*[height<=\(height)]+ba/b[height<=\(height)]"
        guard let video = pickVideo(probe: probe, height: height, context: context) else { return fallback }

        // A muxed format already carries its audio.
        if (video.acodec ?? "none") != "none" { return "\(video.formatId)/\(fallback)" }
        if let audioId = pickAudioID(probe: probe, context: context) {
            return "\(video.formatId)+\(audioId)/\(fallback)"
        }
        return "\(video.formatId)+ba/\(fallback)"
    }

    /// The site's own name for a rendition. YouTube calls a 3840×1620 file "2160p", and that
    /// name is what a person expects to see next to a pill, not the raw height.
    static func label(for height: Int, probe: MediaProbe) -> String {
        let notes = probe.videoFormats.filter { $0.height == height }.compactMap(\.formatNote)
        if let note = notes.first(where: { $0.range(of: "^[0-9]{3,4}p$", options: .regularExpression) != nil }) {
            return note
        }
        return "\(height)p"
    }

    static func qualityLabel(for option: QualityOption, container: VideoContainer) -> String {
        if option.kind == .audio { return "Audio" }
        if let tier = option.tierLabel { return tier }
        if let height = option.height { return "\(height)p" }
        return "Best"
    }

    // MARK: - Ranking

    /// Codecs macOS plays without a converter, in the order that costs the least to decode.
    private static func codecRank(_ format: MediaFormat, context: Context) -> Int {
        let codec = (format.vcodec ?? "").lowercased()
        switch context.preferCodec {
        case .h264: return codec.hasPrefix("avc1") ? 0 : 3
        case .h265: return codec.hasPrefix("hev") || codec.hasPrefix("hvc1") ? 0 : 3
        case .av1: return codec.hasPrefix("av01") ? 0 : 3
        case .vp9: return codec.hasPrefix("vp9") || codec.hasPrefix("vp09") ? 0 : 3
        case .macos:
            if codec.hasPrefix("avc1") { return 0 }
            if codec.hasPrefix("hev") || codec.hasPrefix("hvc1") { return 1 }
            if codec.hasPrefix("av01") { return 2 }
            return 4
        case .any:
            // MP4 must open in QuickTime; VP9 in MP4 does not, so it ranks last.
            if context.container == .webm {
                if codec.hasPrefix("vp9") || codec.hasPrefix("vp09") { return 0 }
                if codec.hasPrefix("av01") { return 1 }
                return 2
            }
            if codec.hasPrefix("avc1") { return 0 }
            if codec.hasPrefix("hev") || codec.hasPrefix("hvc1") { return 1 }
            if codec.hasPrefix("av01") { return 2 }
            if codec.hasPrefix("vp9") || codec.hasPrefix("vp09") { return 4 }
            return 3
        }
    }

    private static func pickVideo(probe: MediaProbe, height: Int, context: Context) -> MediaFormat? {
        // A muxed stream can bring a dub with it. When the site also offers the recorded track on
        // its own, a muxed stream counts only if it is the recorded one.
        let separateOriginal = probe.audioFormats.contains { $0.isOriginalAudioTrack }
        let candidates = probe.videoFormats.filter {
            guard ($0.height ?? 0) == height, $0.hasDRM != true else { return false }
            guard separateOriginal, ($0.acodec ?? "none") != "none" else { return true }
            return $0.isOriginalAudioTrack
        }
        guard !candidates.isEmpty else { return nil }
        return candidates.max { lhs, rhs in
            let l = score(lhs), r = score(rhs)
            if l.rank != r.rank { return l.rank > r.rank }
            if l.hdr != r.hdr { return l.hdr < r.hdr }
            if l.fps != r.fps { return l.fps < r.fps }
            return l.rate < r.rate
        }

        func score(_ format: MediaFormat) -> (rank: Int, hdr: Int, fps: Double, rate: Double) {
            let hdr = context.preferHDR && format.isHDR ? 1 : 0
            let fps = format.fps ?? 0
            let rate = format.tbr ?? format.vbr ?? 0
            return (codecRank(format, context: context), hdr, fps, rate)
        }
    }

    /// The spoken language matters more than a few kbps. A dub often carries a higher bit rate
    /// than the recording, so the loudest track alone can be the wrong language: on a nine-track
    /// video the Spanish dub beat the original by 15 kbps. A track that describes the picture for
    /// blind listeners is never taken.
    /// Order: the recorded track, then the language the site says the video is in, then the
    /// loudest track left.
    private static func pickAudioID(probe: MediaProbe, context: Context) -> String? {
        let candidates = probe.audioFormats.filter { $0.hasDRM != true && !$0.isDescriptiveAudio }
        guard !candidates.isEmpty else { return nil }
        let pool = recorded(probe: probe, candidates: candidates)
        let best = pool.max { ($0.abr ?? 0) < ($1.abr ?? 0) }
        return best?.formatId
    }

    /// The recorded track, or the tracks in the video's own language, or everything.
    private static func recorded(probe: MediaProbe, candidates: [MediaFormat]) -> [MediaFormat] {
        let original = candidates.filter(\.isOriginalAudioTrack)
        if !original.isEmpty { return original }
        if let spoken = probe.language?.lowercased(), !spoken.isEmpty {
            let language = spoken.split(separator: "-").first.map(String.init) ?? spoken
            let same = candidates.filter {
                ($0.language ?? "").lowercased().hasPrefix(language)
            }
            if !same.isEmpty { return same }
        }
        return candidates
    }

    // MARK: - Labels and estimates

    private static func hasHDR(at height: Int, probe: MediaProbe) -> Bool {
        probe.videoFormats.contains { $0.height == height && $0.isHDR }
    }

    private static func fpsLabel(probe: MediaProbe, height: Int) -> String? {
        let fps = probe.videoFormats.filter { $0.height == height }.compactMap(\.fps).max()
        guard let fps, fps > 30 else { return nil }
        return "\(Int(fps.rounded())) fps"
    }

    private static func badges(probe: MediaProbe, height: Int?, context: Context) -> [String] {
        var result: [String] = []
        if let height, hasHDR(at: height, probe: probe) { result.append("HDR") }
        if let height {
            let fps = probe.videoFormats.filter { $0.height == height }.compactMap(\.fps).max() ?? 0
            if fps > 50 { result.append("\(Int(fps.rounded())) fps") }
        }
        return result
    }

    private static func estimatedBytes(probe: MediaProbe, height: Int?, context: Context) -> Int64? {
        guard let height else { return nil }
        var total: Int64 = 0
        var known = false
        let candidates = probe.videoFormats.filter { $0.height == height }
        if let video = candidates.max(by: { ($0.bytes ?? 0) < ($1.bytes ?? 0) }) {
            if let bytes = video.bytes { total += bytes; known = true }
            else if let tbr = video.tbr { total += Int64(tbr * 1000 / 8 * (probe.duration ?? 0)); known = true }
        }
        if let audio = probe.audioFormats.max(by: { ($0.bytes ?? 0) < ($1.bytes ?? 0) }) {
            if let bytes = audio.bytes { total += bytes }
            else if let abr = audio.abr { total += Int64(abr * 1000 / 8 * (probe.duration ?? 0)) }
        }
        if !known, let duration = probe.duration, duration > 1 {
            let mbpsByHeight: Double = height >= 2160 ? 20 : height >= 1440 ? 10 : height >= 1080 ? 5 : height >= 720 ? 2.5 : 1.2
            total = Int64(mbpsByHeight * 1_000_000 / 8 * duration)
        }
        return total > 0 ? total : nil
    }

    private static func estimatedAudioBytes(probe: MediaProbe, kbps: Int) -> Int64? {
        guard let duration = probe.duration, duration > 1 else { return nil }
        return Int64(Double(kbps) * 1000 / 8 * duration)
    }
}
