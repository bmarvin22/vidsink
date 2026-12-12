import SwiftUI

/// A live look at the queue on the Downloads screen, so a running download needs no detour.
struct LiveQueueStrip: View {
    @Environment(AppModel.self) private var model

    private var live: [DownloadItem] {
        model.items.filter { $0.state.isActive || $0.state.isWaiting }
    }

    private var shown: [DownloadItem] { Array(live.prefix(3)) }

    private var summary: String {
        var parts: [String] = []
        let running = model.activeCount
        let waiting = model.queuedCount
        if running > 0 { parts.append("\(running) running") }
        if waiting > 0 { parts.append("\(waiting) waiting") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Hairline()
            VStack(spacing: 0) {
                ForEach(shown) { item in
                    LiveQueueRow(item: item)
                    if item.id != shown.last?.id {
                        Hairline()
                            .padding(.leading, 84)
                    }
                }
            }
        }
        .glassSurface(cornerRadius: Radius.card)
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private var header: some View {
        Button {
            model.section = .queue
        } label: {
            HStack(spacing: Metric.gap8) {
                StatusDot(color: model.totalSpeed > 0 ? Theme.accent : Theme.textMuted.opacity(0.5))
                Text(model.activeCount > 0 ? "Downloading" : "Queue")
                    .font(TypeScale.cardTitle)
                    .foregroundStyle(Theme.textPrimary)
                Text(summary)
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
                    .monospacedDigit()
                if live.count > shown.count {
                    Text("· \(live.count - shown.count) more")
                        .font(TypeScale.mono)
                        .foregroundStyle(Theme.textMuted)
                }
                Spacer(minLength: Metric.gap8)
                if model.totalSpeed > 0 {
                    Text(Int64(model.totalSpeed).byteSpeedLabel)
                        .font(TypeScale.mono)
                        .foregroundStyle(Theme.textSecondary)
                        .monospacedDigit()
                }
                HStack(spacing: 4) {
                    Text("Queue")
                        .font(TypeScale.metaMedium)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(Theme.textMuted)
            }
            .padding(.horizontal, Metric.gap16)
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Open the queue")
    }
}

// MARK: - One compact row

private struct LiveQueueRow: View {
    @Environment(AppModel.self) private var model
    var item: DownloadItem

    @State private var isHovering = false

    var body: some View {
        Button {
            model.section = .queue
        } label: {
            HStack(spacing: Metric.gap12) {
                ThumbnailView(url: item.thumbnailURL.flatMap(URL.init(string:)), cornerRadius: 4)
                    .frame(width: 56, height: 32)

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(TypeScale.bodyMedium)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    HStack(spacing: Metric.gap8) {
                        ByteRuler(progress: item.progress, tint: tint)
                            .frame(height: 3)
                        Text(stateLabel)
                            .font(TypeScale.mono)
                            .foregroundStyle(Theme.textMuted)
                            .monospacedDigit()
                            .lineLimit(1)
                            .frame(width: 108, alignment: .trailing)
                    }
                }
            }
            .padding(.horizontal, Metric.gap16)
            .frame(height: 52)
            .background(isHovering ? Theme.raised.opacity(0.28) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(Motion.feedback, value: isHovering)
    }

    private var tint: Color {
        switch item.state {
        case .paused: Theme.textMuted.opacity(0.55)
        case .queued, .preparing: Theme.textMuted.opacity(0.55)
        default: Theme.accent
        }
    }

    private var stateLabel: String {
        switch item.state {
        case .downloading:
            var parts: [String] = ["\(Int((item.progress * 100).rounded()))%"]
            if let eta = item.etaSeconds, eta > 0 { parts.append("\(Int(eta))s left") }
            return parts.joined(separator: " · ")
        case .postprocessing, .moving:
            return "Converting"
        case .paused:
            return "\(Int((item.progress * 100).rounded()))% · paused"
        default:
            return "Waiting"
        }
    }
}
