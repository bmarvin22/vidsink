import SwiftUI
import AppKit

/// The menu bar popover: aggregate progress, the first five downloads, three quiet actions (F-90).
struct MenuBarPopover: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var isDropTarget = false

    var body: some View {
        VStack(alignment: .leading, spacing: Metric.gap12) {
            header

            if model.activeItems.isEmpty {
                HStack(spacing: Metric.gap8) {
                    Text("Nothing downloading")
                        .font(TypeScale.body)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 0)
                    if !model.waitingItems.isEmpty {
                        QuietCount(value: model.waitingItems.count)
                    }
                }
                .padding(.vertical, Metric.gap4)
                Text("Drop a link anywhere here to add it")
                    .font(TypeScale.meta)
                    .foregroundStyle(Theme.textMuted)
            } else {
                summary
                VStack(spacing: Metric.gap4) {
                    ForEach(model.activeItems.prefix(5)) { item in
                        row(item)
                    }
                }
            }

            Hairline()

            HStack(spacing: Metric.gap8) {
                SecondaryButton(title: "Open VidSink", symbol: "macwindow") {
                    openMainWindow()
                }
                Spacer(minLength: 0)
                Button(model.isPausedAll ? "Resume all" : "Pause all") {
                    if model.isPausedAll { model.resumeAll() } else { model.pauseAll() }
                }
                .buttonStyle(.plain)
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textSecondary)
                Button(model.settings.dropPanel ? "Hide panel" : "Drop panel") {
                    model.setDropPanelVisible(!model.settings.dropPanel)
                }
                .buttonStyle(.plain)
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textSecondary)
                .help("Show a small window that stays above other apps and takes a dropped link")
                Button("Quit") { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .font(TypeScale.meta)
                    .foregroundStyle(Theme.textMuted)
            }
        }
        .padding(Metric.gap16)
        .frame(width: 300)
        .glassSurface(cornerRadius: 0, fallback: Theme.card)
        .overlay(
            Rectangle()
                .strokeBorder(isDropTarget ? Theme.accent : Color.clear, lineWidth: 2)
        )
        .onDrop(of: [.url, .fileURL, .plainText], isTargeted: $isDropTarget) { providers in
            DropHandler.handle(providers) { text in
                model.handleIncomingText(text)
            }
            return true
        }
    }

    private var header: some View {
        HStack(spacing: Metric.gap8) {
            VidSinkMark(size: 18)
            Text("VidSink")
                .font(TypeScale.bodyMedium)
                .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: 0)
            if model.activeCount > 0 {
                Text("\(model.activeCount) active")
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
                    .monospacedDigit()
            }
        }
    }

    private var summary: some View {
        VStack(spacing: Metric.gap8) {
            ByteRuler(progress: model.aggregateProgress)
            HStack(spacing: Metric.gap8) {
                Text("\(Int(model.aggregateProgress * 100))%")
                    .font(TypeScale.monoMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .monospacedDigit()
                Spacer(minLength: 0)
                if model.totalSpeed > 0 {
                    Text(Int64(model.totalSpeed).byteSpeedLabel)
                        .font(TypeScale.mono)
                        .foregroundStyle(Theme.textSecondary)
                        .monospacedDigit()
                }
            }
        }
    }

    private func row(_ item: DownloadItem) -> some View {
        HStack(spacing: Metric.gap8) {
            ThumbnailView(url: item.thumbnailURL.flatMap(URL.init(string:)), cornerRadius: 3)
                .frame(width: 34, height: 19)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(TypeScale.meta)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text(item.state == .paused ? "Paused" : item.statusLine)
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(1)
            }
            Spacer(minLength: Metric.gap4)
            Text("\(Int(item.progress * 100))%")
                .font(TypeScale.mono)
                .foregroundStyle(Theme.textSecondary)
                .monospacedDigit()
            compactButton(item.state == .paused ? "play.fill" : "pause.fill",
                          help: item.state == .paused ? "Resume" : "Pause") {
                if item.state == .paused { model.resume(item) } else { model.pause(item) }
            }
            compactButton("xmark", help: "Cancel") { model.cancel(item) }
        }
        .frame(height: 34)
    }

    private func compactButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func openMainWindow() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}
