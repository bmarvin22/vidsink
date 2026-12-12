import SwiftUI

/// What VidSink read from the link: the video's own frame, then the facts.
struct PreviewCard: View {
    var probe: MediaProbe

    var body: some View {
        PanelCard(padding: Metric.gap12) {
            HStack(alignment: .top, spacing: Metric.gap16) {
                thumbnail
                VStack(alignment: .leading, spacing: 5) {
                    Text(probe.displayTitle)
                        .font(TypeScale.cardTitle)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                        .help(probe.displayTitle)
                    Text(metaLine)
                        .font(TypeScale.mono)
                        .foregroundStyle(Theme.textMuted)
                        .lineLimit(1)
                    if !badges.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(badges, id: \.self) { badge in
                                QuietBadge(text: badge)
                            }
                        }
                        .padding(.top, 1)
                    }
                    if let uploader = probe.uploader ?? probe.channel, !uploader.isEmpty {
                        Text(uploader)
                            .font(TypeScale.meta)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var thumbnail: some View {
        ZStack(alignment: .bottomTrailing) {
            ThumbnailView(url: probe.bestThumbnailURL)
                .frame(width: 148)
            if let duration = probe.duration, !probe.isLiveStream {
                Text(duration.durationClock)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .frame(height: 17)
                    .background(Capsule().fill(Color.black.opacity(0.62)))
                    .padding(6)
            }
        }
        .frame(width: 148)
    }

    private var metaLine: String {
        var parts: [String] = [probe.siteLabel]
        if probe.isLiveStream {
            parts.append("Live now")
        } else if let duration = probe.duration {
            parts.append(duration.durationClock)
        }
        if let views = probe.viewCount, views > 0 {
            parts.append(views.formatted(.number.notation(.compactName)) + " views")
        }
        return parts.joined(separator: " · ")
    }

    private var badges: [String] {
        var result: [String] = []
        if probe.hasHDR { result.append("HDR") }
        if let fps = probe.maxFPS, fps > 50 { result.append("\(Int(fps.rounded())) fps") }
        if !probe.subtitleLanguages.isEmpty { result.append("Subtitles") }
        if probe.isPlaylist, let count = probe.playlistCount ?? probe.entries?.count {
            result.append("Playlist of \(count)")
        }
        return result
    }
}

struct QuietBadge: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 5)
            .frame(height: 17)
            .background(
                RoundedRectangle(cornerRadius: Radius.keycap, style: .continuous)
                    .fill(Theme.raised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.keycap, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            )
    }
}
