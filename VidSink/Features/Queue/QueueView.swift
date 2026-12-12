import SwiftUI
import AppKit

// MARK: - Search field (shared by the queue, library and history screens)

struct VidSinkSearchField: View {
    var placeholder: String
    @Binding var text: String
    var maxWidth: CGFloat = 260

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: Metric.gap8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Theme.textMuted)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(TypeScale.body)
                .foregroundStyle(Theme.textPrimary)
                .focused($isFocused)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textMuted)
                }
                .buttonStyle(.plain)
                .help("Clear")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: Metric.controlHeight)
        .frame(maxWidth: maxWidth)
        .background(
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .fill(Theme.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(isFocused ? Theme.accent.opacity(0.6) : Theme.hairline, lineWidth: 1)
        )
        .animation(Motion.feedback, value: isFocused)
    }
}

// MARK: - Queue screen

struct QueueView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        VStack(spacing: 0) {
            header
            Hairline()

            if model.filteredQueue.isEmpty {
                EmptyStateView(
                    symbol: "tray",
                    title: "Nothing is downloading",
                    message: "Paste a link on the Downloads screen and pick a quality"
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: Metric.gap24) {
                        section("Active", activeRows)
                        section("Waiting", waitingRows)
                        section("Paused", model.filteredQueue.filter { $0.state == .paused })
                        section("Finished", finishedRows)
                        section("Failed", model.filteredQueue.filter { $0.state == .failed })
                    }
                    .padding(.horizontal, Metric.pagePadding)
                    .padding(.vertical, Metric.gap20)
                }
                .scrollIndicators(.never)
            }

            Hairline()
            footer
        }
        .background(Theme.page)
    }

    // MARK: Header

    private var header: some View {
        @Bindable var model = model
        return HStack(spacing: Metric.gap12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Queue")
                    .font(TypeScale.screenTitle)
                    .foregroundStyle(Theme.textPrimary)
                Text("\(model.activeCount) running · \(model.queuedCount) waiting")
                    .font(TypeScale.meta)
                    .foregroundStyle(Theme.textMuted)
                    .monospacedDigit()
            }

            Spacer(minLength: Metric.gap16)

            VidSinkSearchField(placeholder: "Filter downloads", text: $model.queueSearch, maxWidth: 260)

            SecondaryButton(
                title: model.isPausedAll ? "Resume all" : "Pause all",
                symbol: model.isPausedAll ? "play.fill" : "pause.fill",
                isEnabled: model.activeCount > 0 || model.isPausedAll
            ) {
                if model.isPausedAll { model.resumeAll() } else { model.pauseAll() }
            }
        }
        .padding(.horizontal, Metric.pagePadding)
        .frame(height: 64)
    }

    // MARK: Rows

    private var activeRows: [DownloadItem] {
        model.filteredQueue.filter { $0.state.isActive || $0.state == .preparing }
    }

    private var waitingRows: [DownloadItem] {
        model.filteredQueue.filter { $0.state.isWaiting }
    }

    private var finishedRows: [DownloadItem] {
        model.filteredQueue.filter { $0.state == .completed || $0.state == .canceled }
    }

    @ViewBuilder
    private func section(_ title: String, _ items: [DownloadItem]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: Metric.gap8) {
                SectionLabel(text: title, trailing: "\(items.count)")

                VStack(spacing: 0) {
                    ForEach(items) { item in
                        QueueRow(item: item)
                        if item.id != items.last?.id {
                            Hairline()
                                .padding(.leading, 120)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .fill(Theme.card)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(Theme.hairline, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: Metric.gap16) {
            HStack(spacing: Metric.gap8) {
                StatusDot(color: model.totalSpeed > 0 ? Theme.accent : Theme.textMuted.opacity(0.5))
                MetaValue(
                    text: model.totalSpeed > 0 ? Int64(model.totalSpeed).byteSpeedLabel : "Idle",
                    tint: model.totalSpeed > 0 ? Theme.textSecondary : Theme.textMuted
                )
            }

            Text("·")
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textMuted)

            MetaValue(text: model.diskFreeLabel)

            Spacer(minLength: Metric.gap16)

            HStack(spacing: Metric.gap8) {
                Text("At once")
                    .font(TypeScale.meta)
                    .foregroundStyle(Theme.textMuted)
                Stepper(
                    "",
                    value: Binding(
                        get: { model.settings.concurrency },
                        set: { model.settings.concurrency = $0 }
                    ),
                    in: 1...6
                )
                .labelsHidden()
                .controlSize(.small)
                Text("\(model.settings.concurrency)")
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textSecondary)
                    .monospacedDigit()
                    .frame(width: 10, alignment: .trailing)
            }

            ThrottleMenu()

            SecondaryButton(title: "Clear finished", isEnabled: !finishedRows.isEmpty) {
                model.clearCompleted()
            }
        }
        .padding(.horizontal, Metric.pagePadding)
        .frame(height: 52)
        .background(Theme.sidebar.opacity(0.35))
    }
}

// MARK: - Throttle

private struct ThrottlePreset: Identifiable {
    var title: String
    var kbps: Int
    var id: Int { kbps }
}

private struct ThrottleMenu: View {
    @Environment(AppModel.self) private var model

    private let presets: [ThrottlePreset] = [
        ThrottlePreset(title: "No limit", kbps: 0),
        ThrottlePreset(title: "1 MB/s", kbps: 1024),
        ThrottlePreset(title: "5 MB/s", kbps: 5120),
        ThrottlePreset(title: "10 MB/s", kbps: 10240),
        ThrottlePreset(title: "25 MB/s", kbps: 25600)
    ]

    private var label: String {
        presets.first { $0.kbps == model.settings.throttleKBps }?.title
            ?? "\(model.settings.throttleKBps / 1024) MB/s"
    }

    var body: some View {
        Menu {
            ForEach(presets) { preset in
                Button {
                    model.settings.throttleKBps = preset.kbps
                } label: {
                    if model.settings.throttleKBps == preset.kbps {
                        Label(preset.title, systemImage: "checkmark")
                    } else {
                        Text(preset.title)
                    }
                }
            }
        } label: {
            HStack(spacing: Metric.gap4) {
                Image(systemName: "speedometer")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.textMuted)
                Text(label)
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Limit the download speed")
    }
}
