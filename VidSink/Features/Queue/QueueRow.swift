import SwiftUI
import AppKit

// MARK: - One queue row

struct QueueRow: View {
    @Environment(AppModel.self) private var model
    var item: DownloadItem

    @State private var isHovering = false

    var body: some View {
        HStack(alignment: .center, spacing: Metric.gap12) {
            thumbnail

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: Metric.gap8) {
                    Text(item.title)
                        .font(TypeScale.cardTitle)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if item.isLive {
                        liveTag
                    }
                    Spacer(minLength: Metric.gap8)
                    trailingStatus
                }

                metaLine

                if item.state == .failed {
                    failureLine
                } else {
                    ByteRuler(progress: item.progress, tint: rulerTint)
                        .frame(height: 4)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            controls
                .opacity(item.state.isActive || item.state == .paused || item.state == .failed || isHovering ? 1 : 0.55)
        }
        .padding(.horizontal, Metric.gap16)
        .padding(.vertical, Metric.gap12)
        .frame(minHeight: 78)
        .background(isHovering ? Theme.raised.opacity(0.28) : Color.clear)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .animation(Motion.feedback, value: isHovering)
        .contextMenu { rowMenu }
    }

    // MARK: Pieces

    private var thumbnail: some View {
        ZStack {
            ThumbnailView(url: item.thumbnailURL.flatMap(URL.init(string:)), cornerRadius: 6)
                .frame(width: 96, height: 54)
            if item.isAudio {
                Image(systemName: "waveform")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(5)
                    .background(Circle().fill(.black.opacity(0.45)))
            }
        }
        .frame(width: 96, height: 54)
    }

    private var liveTag: some View {
        HStack(spacing: 4) {
            StatusDot(color: Theme.danger)
            Text("Live")
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private var metaLine: some View {
        HStack(spacing: Metric.gap4) {
            Text(metaText)
                .font(TypeScale.mono)
                .foregroundStyle(Theme.textMuted)
                .monospacedDigit()
                .lineLimit(1)
            if item.priority == 2 {
                Text("· high priority")
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
            }
        }
    }

    private var failureLine: some View {
        HStack(spacing: 6) {
            StatusDot(color: Theme.danger)
            Text(item.errorMessage ?? "Something went wrong")
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            if item.errorLog != nil {
                Button("Copy log") { model.copyLog(item) }
                    .buttonStyle(.plain)
                    .font(TypeScale.metaMedium)
                    .foregroundStyle(Theme.accent)
            }
        }
    }

    @ViewBuilder
    private var trailingStatus: some View {
        switch item.state {
        case .completed:
            HStack(spacing: 5) {
                StatusDot(color: Theme.success)
                Text(doneLabel)
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
                    .monospacedDigit()
            }
        case .failed:
            Text("\(Int(item.progress * 100))%")
                .font(TypeScale.monoMedium)
                .foregroundStyle(Theme.textMuted)
                .monospacedDigit()
        case .canceled:
            Text("Canceled")
                .font(TypeScale.mono)
                .foregroundStyle(Theme.textMuted)
        case .paused:
            Text("Paused")
                .font(TypeScale.mono)
                .foregroundStyle(Theme.textSecondary)
        default:
            VStack(alignment: .trailing, spacing: 1) {
                Text("\(Int((item.progress * 100).rounded()))%")
                    .font(TypeScale.monoMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .monospacedDigit()
                if item.progress > 0 {
                    Text(remainingLabel)
                        .font(TypeScale.mono)
                        .foregroundStyle(Theme.textMuted)
                        .monospacedDigit()
                }
            }
            .frame(width: 84, alignment: .trailing)
        }
    }

    @ViewBuilder
    private var controls: some View {
        HStack(spacing: 0) {
            switch item.state {
            case .downloading, .postprocessing, .preparing, .moving:
                IconButton(symbol: "pause.fill", help: "Pause") { model.pause(item) }
                IconButton(symbol: "xmark", help: "Cancel") { model.cancel(item) }
            case .paused:
                IconButton(symbol: "play.fill", help: "Resume") { model.resume(item) }
                IconButton(symbol: "xmark", help: "Cancel") { model.cancel(item) }
            case .queued:
                IconButton(symbol: "xmark", help: "Remove from the queue") { model.remove(item) }
            case .completed:
                SecondaryButton(title: "Show", isEnabled: item.outputPath != nil) {
                    model.reveal(item.outputPath)
                }
            case .failed:
                SecondaryButton(title: "Retry") { model.retry(item) }
            case .canceled, .idle, .ready, .probing:
                IconButton(symbol: "arrow.clockwise", help: "Try again") { model.retry(item) }
            }

            Menu {
                rowMenu
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More")
        }
    }

    @ViewBuilder
    private var rowMenu: some View {
        if item.state == .queued {
            Menu("Priority") {
                Button {
                    model.setPriority(item, priority: 2)
                } label: {
                    Label("High", systemImage: item.priority == 2 ? "checkmark" : "bolt")
                }
                Button {
                    model.setPriority(item, priority: 1)
                } label: {
                    Label("Normal", systemImage: item.priority == 1 ? "checkmark" : "minus")
                }
                Button {
                    model.setPriority(item, priority: 0)
                } label: {
                    Label("Low", systemImage: item.priority == 0 ? "checkmark" : "arrow.down")
                }
            }
            Button("Move up") { model.movePriorityUp(item) }
            Button("Move down") { model.movePriorityDown(item) }
            Divider()
        }

        if item.outputPath != nil {
            Button("Show in Finder") { model.reveal(item.outputPath) }
            Button("Open file") { model.open(item.outputPath) }
            Button("Copy path") { model.copyPath(item.outputPath) }
            Divider()
        }

        Button("Copy source link") { model.copySourceURL(item.url) }

        if item.errorLog != nil {
            Button("Copy log") { model.copyLog(item) }
        }

        if item.state != .downloading && item.state != .queued {
            Button("Retry") { model.retry(item) }
        }

        if item.state == .failed || item.state == .completed || item.state == .canceled {
            Button("Remove from the queue") { model.remove(item) }
        } else {
            Button("Cancel") { model.cancel(item) }
        }
    }

    // MARK: Text

    private var metaText: String {
        var parts: [String] = [item.domain, item.qualityLabel]
        if item.isAudio {
            parts.append(item.preset.audioFormat.title)
        } else {
            parts.append(item.preset.container.title)
        }
        if item.state == .downloading {
            if item.isWaitingForSite { parts.append("waiting for the site") }
            if item.speedBps > 0 { parts.append(Int64(item.speedBps).byteSpeedLabel) }
            if let eta = item.etaSeconds, eta > 0 { parts.append("\(Int(eta))s left") }
        } else if item.state == .queued {
            parts.append(item.statusLine.lowercased())
        } else if item.state == .postprocessing {
            parts.append("converting")
        } else if item.state == .completed, let bytes = item.bytesTotal {
            parts.append(bytes.byteSizeLabel)
        }
        return parts.joined(separator: " · ")
    }

    private var remainingLabel: String {
        if item.isWaitingForSite { return "Waiting" }
        guard let remaining = item.remainingBytes else { return "" }
        return remaining.byteSizeLabel
    }

    private var doneLabel: String {
        guard let finishedAt = item.finishedAt else { return "Done" }
        return "Done \(finishedAt.compactRelative)"
    }

    private var rulerTint: Color {
        switch item.state {
        case .completed: Theme.success
        case .failed: Theme.danger
        case .paused, .queued, .canceled: Theme.textMuted.opacity(0.55)
        default: Theme.accent
        }
    }
}
