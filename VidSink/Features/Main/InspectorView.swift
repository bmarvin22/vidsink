import SwiftUI

/// The right rail: what will be written, where it goes, and the two things you can do about it.
struct InspectorView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    group {
                        InspectorRow(label: "Resolution", value: resolutionLabel)
                        InspectorRow(label: "Frame rate", value: frameRateLabel)
                        InspectorRow(label: "Video bitrate", value: bitrateLabel)
                        InspectorRow(label: "Audio", value: audioLabel)
                        InspectorRow(label: "Estimated size", value: sizeLabel)
                    }
                    Hairline().padding(.vertical, Metric.gap12)
                    group {
                        InspectorRow(label: "Destination", value: model.destinationLabel)
                        InspectorRow(label: "Free space", value: model.diskFreeLabel)
                    }
                    Hairline().padding(.vertical, Metric.gap12)
                    VStack(alignment: .leading, spacing: Metric.gap8) {
                        SecondaryButton(title: "Open folder", symbol: "folder") {
                            model.openOutputFolder()
                        }
                        SecondaryButton(title: "Copy command", symbol: "terminal") {
                            copyCommand()
                        }
                    }
                }
                .padding(.horizontal, Metric.gap20)
                .padding(.bottom, Metric.gap20)
            }
            .scrollIndicators(.never)
        }
        .glassSurface(cornerRadius: 0, fallback: Theme.page)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Metric.gap4) {
            Text("Format")
                .font(TypeScale.sectionLabel)
                .foregroundStyle(Theme.textMuted)
            Text(summary)
                .font(TypeScale.cardTitle)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Metric.gap20)
        .padding(.top, Metric.gap20)
        .padding(.bottom, Metric.gap16)
    }

    private func group<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Metric.gap8) {
            content()
        }
    }

    // MARK: - Values

    private var videoFormat: MediaFormat? {
        guard let probe = model.probe else { return nil }
        let height = model.selectedQuality?.height
        let formats = probe.videoFormats
        if let height {
            return formats.filter { $0.height == height }.max { ($0.tbr ?? 0) < ($1.tbr ?? 0) }
        }
        return formats.max { ($0.height ?? 0) < ($1.height ?? 0) }
    }

    private var audioFormat: MediaFormat? {
        model.probe?.audioFormats.max { ($0.abr ?? 0) < ($1.abr ?? 0) }
    }

    private var summary: String {
        guard model.probe != nil else {
            return "Nothing read yet"
        }
        if model.selectedQuality?.kind == .audio {
            return "\(model.preset.audioFormat.title) · \(model.preset.audioBitrate) kbps"
        }
        let container = model.preset.container.title
        let video = codecName(videoFormat?.vcodec)
        let audio = codecName(audioFormat?.acodec)
        let parts = [container, [video, audio].compactMap { $0 }.joined(separator: " + ")]
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var resolutionLabel: String {
        if let format = videoFormat, let width = format.width, let height = format.height {
            return "\(width) × \(height)"
        }
        if let height = model.selectedQuality?.height {
            return "\(height)p"
        }
        return "—"
    }

    private var frameRateLabel: String {
        guard let fps = videoFormat?.fps, fps > 0 else { return "—" }
        return "\(Int(fps.rounded())) fps"
    }

    private var bitrateLabel: String {
        if let tbr = videoFormat?.tbr, tbr > 0 {
            return tbr >= 1000 ? String(format: "%.1f Mbps", tbr / 1000) : String(format: "%.0f kbps", tbr)
        }
        if let vbr = videoFormat?.vbr, vbr > 0 {
            return vbr >= 1000 ? String(format: "%.1f Mbps", vbr / 1000) : String(format: "%.0f kbps", vbr)
        }
        return "—"
    }

    private var audioLabel: String {
        guard let format = audioFormat else { return "—" }
        var parts: [String] = []
        if let codec = codecName(format.acodec) { parts.append(codec) }
        if let abr = format.abr, abr > 0 { parts.append("\(Int(abr.rounded())) kbps") }
        if let channels = format.audioChannels, channels > 2 { parts.append("\(channels) ch") }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }

    private var sizeLabel: String {
        guard let bytes = model.estimatedBytes else { return "—" }
        return bytes.byteSizeLabel
    }

    private func codecName(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty, raw != "none" else { return nil }
        let code = raw.lowercased()
        if code.hasPrefix("avc1") || code.hasPrefix("h264") { return "H.264" }
        if code.hasPrefix("hev1") || code.hasPrefix("hvc1") || code.hasPrefix("hevc") { return "HEVC" }
        if code.hasPrefix("av01") || code.hasPrefix("av1") { return "AV1" }
        if code.hasPrefix("vp9") || code.hasPrefix("vp09") { return "VP9" }
        if code.hasPrefix("vp8") { return "VP8" }
        if code.hasPrefix("mp4a") || code == "aac" { return "AAC" }
        if code.hasPrefix("opus") { return "Opus" }
        if code.hasPrefix("vorbis") { return "Vorbis" }
        if code.hasPrefix("ec-3") { return "Dolby Digital Plus" }
        if code.hasPrefix("ac-3") { return "Dolby Digital" }
        if code.hasPrefix("flac") { return "FLAC" }
        if code.hasPrefix("mp3") { return "MP3" }
        return code.prefix(6).uppercased()
    }

    // MARK: - Actions

    private func copyCommand() {
        guard let probe = model.probe, let option = model.selectedQuality else {
            model.showToast("Paste a link first")
            return
        }
        var item = DownloadItem(
            url: probe.webpageURL ?? model.urlText,
            canonicalURL: CanonicalURL.normalize(probe.webpageURL ?? model.urlText),
            title: probe.displayTitle
        )
        item.preset = model.preset
        item.preset.audioOnly = option.kind == .audio
        item.preset.height = option.height
        item.formatSelection = option.formatSelection
        item.destinationFolder = model.settings.outputFolder
        item.filenameTemplate = model.settings.filenameTemplate
        model.copyCommandLine(for: item)
    }
}

private struct InspectorRow: View {
    var label: String
    var value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metric.gap12) {
            Text(label)
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textMuted)
                .frame(width: 82, alignment: .leading)
            Spacer(minLength: 0)
            Text(value)
                .font(TypeScale.mono)
                .foregroundStyle(Theme.textSecondary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .truncationMode(.middle)
                .multilineTextAlignment(.trailing)
                .help(value)
        }
        .frame(minHeight: 20)
    }
}
