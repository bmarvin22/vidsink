import SwiftUI

/// The Downloads screen: one link in, one quality out, nothing else competing.
struct MainView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                header
                ScrollView {
                    VStack(alignment: .leading, spacing: Metric.gap20) {
                        URLDropField()
                        if !model.items.filter({ $0.state.isActive || $0.state.isWaiting }).isEmpty {
                            LiveQueueStrip()
                        }
                        content
                    }
                    .padding(.horizontal, Metric.pagePadding)
                    .padding(.top, Metric.gap8)
                    .padding(.bottom, Metric.gap32)
                    .frame(maxWidth: 760, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.never)
                footer
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            if model.showInspector {
                Rectangle()
                    .fill(Theme.hairline)
                    .frame(width: 1)
                InspectorView()
                    .frame(width: Metric.inspectorWidth)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .background(Theme.page)
        .animation(Motion.enter, value: model.showInspector)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: Metric.gap12) {
            Text("Downloads")
                .font(TypeScale.screenTitle)
                .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: Metric.gap12)
            Button {
                model.pasteFromClipboard()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 12, weight: .medium))
                    Text("Paste")
                        .font(TypeScale.bodyMedium)
                }
                .foregroundStyle(Theme.textSecondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Paste a link from the clipboard")
            KeyCap(text: "⌘⇧V")
        }
        .padding(.horizontal, Metric.pagePadding)
        .frame(height: 56)
    }

    // MARK: - Content by probe state

    @ViewBuilder
    private var content: some View {
        switch model.probeState {
        case .probing:
            HStack(spacing: Metric.gap8) {
                ProgressView()
                    .controlSize(.small)
                Text("Reading the link")
                    .font(TypeScale.body)
                    .foregroundStyle(Theme.textSecondary)
                Spacer(minLength: 0)
            }
            .frame(height: 40)

        case .failed(let message):
            ProbeErrorCard(message: message)

        case .ready:
            if let probe = model.probe {
                VStack(alignment: .leading, spacing: Metric.gap20) {
                    PreviewCard(probe: probe)
                    QualityPicker()
                    if !model.library.isEmpty {
                        recentlySaved
                    }
                }
            }

        case .idle:
            idle
        }
    }

    /// The folder is the product's other half: show what actually landed there.
    private var recentlySaved: some View {
        VStack(alignment: .leading, spacing: Metric.gap8) {
            SectionLabel(text: "Recently saved")
            VStack(spacing: 0) {
                let recent = Array(model.library.prefix(3))
                ForEach(recent) { entry in
                    SavedRow(item: entry)
                    if entry.id != recent.last?.id {
                        Hairline()
                    }
                }
            }
        }
        .padding(.top, Metric.gap8)
    }

    private var idle: some View {
        VStack(alignment: .leading, spacing: Metric.gap16) {
            if model.recentProbes.isEmpty {
                Text(model.items.isEmpty
                     ? "Nothing is queued. Paste a link and VidSink reads the title, the formats and the duration before anything downloads."
                     : "Paste another link. VidSink reads the title, the formats and the duration before anything downloads.")
                    .font(TypeScale.body)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 520, alignment: .leading)
                    .padding(.top, Metric.gap4)
            } else {
                SectionLabel(text: "Read recently")
                VStack(spacing: 0) {
                    let recent = Array(model.recentProbes.prefix(5))
                    ForEach(recent.indices, id: \.self) { index in
                        RecentLinkRow(probe: recent[index])
                        if index < recent.count - 1 {
                            Hairline()
                        }
                    }
                }
            }
        }
        .padding(.top, Metric.gap8)
    }

    // MARK: - Footer

    private var footer: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: Metric.gap8) {
                Image(systemName: "folder")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(Theme.textMuted)
                Text("Saves to \(model.destinationLabel)")
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let bytes = model.estimatedBytes {
                    Text("·")
                        .font(TypeScale.meta)
                        .foregroundStyle(Theme.textMuted)
                    MetaValue(text: bytes.byteSizeLabel)
                }
                Spacer(minLength: Metric.gap16)
                KeyCap(text: "⌘↩")
                PrimaryButton(title: "Download", symbol: "arrow.down", isEnabled: model.canDownload) {
                    model.requestDownload()
                }
            }
            .padding(.horizontal, Metric.pagePadding)
            .frame(height: 64)
        }
    }
}

// MARK: - Error state

private struct ProbeErrorCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    var message: String

    private var suggestsBrowser: Bool {
        let lower = message.lowercased()
        return lower.contains("not supported") || lower.contains("no downloadable") || lower.contains("built-in browser")
    }

    private var suggestsFolder: Bool {
        let lower = message.lowercased()
        return lower.contains("disk space") || lower.contains("permission")
    }

    var body: some View {
        PanelCard {
            VStack(alignment: .leading, spacing: Metric.gap12) {
                HStack(alignment: .top, spacing: Metric.gap8) {
                    StatusDot(color: Theme.danger)
                        .padding(.top, 6)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(message)
                            .font(TypeScale.bodyMedium)
                            .foregroundStyle(Theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Nothing was downloaded")
                            .font(TypeScale.meta)
                            .foregroundStyle(Theme.textMuted)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: Metric.gap8) {
                    SecondaryButton(title: "Try again", symbol: "arrow.clockwise") {
                        model.runProbe(model.urlText)
                    }
                    if suggestsBrowser {
                        SecondaryButton(title: "Try the built-in browser", symbol: "safari") {
                            model.showBrowser = true
                            openWindow(id: "browser")
                        }
                    }
                    if suggestsFolder {
                        SecondaryButton(title: "Choose another folder", symbol: "folder") {
                            model.chooseOutputFolder()
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

// MARK: - Saved files

private struct SavedRow: View {
    @Environment(AppModel.self) private var model
    var item: LibraryItem
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: Metric.gap12) {
            ThumbnailView(url: item.thumbnailURL.flatMap(URL.init(string:)), cornerRadius: 4)
                .frame(width: 64, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(TypeScale.body)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text(meta)
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(1)
            }
            Spacer(minLength: Metric.gap8)
            SecondaryButton(title: "Show") {
                model.reveal(item.path)
            }
            .opacity(isHovering ? 1 : 0.55)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .fill(isHovering ? Theme.raised.opacity(0.5) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .animation(Motion.feedback, value: isHovering)
    }

    private var meta: String {
        var parts: [String] = []
        if let bytes = item.bytes { parts.append(bytes.byteSizeLabel) }
        parts.append(item.qualityLabel)
        if let duration = item.duration { parts.append(duration.durationClock) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Recent links

private struct RecentLinkRow: View {
    @Environment(AppModel.self) private var model
    var probe: MediaProbe
    @State private var isHovering = false

    var body: some View {
        Button {
            if let link = probe.webpageURL { model.runProbe(link) }
        } label: {
            HStack(spacing: Metric.gap12) {
                ThumbnailView(url: probe.bestThumbnailURL, cornerRadius: 4)
                    .frame(width: 64, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(probe.displayTitle)
                        .font(TypeScale.body)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Text(metaLine)
                        .font(TypeScale.mono)
                        .foregroundStyle(Theme.textMuted)
                        .lineLimit(1)
                }
                Spacer(minLength: Metric.gap8)
                Image(systemName: "arrow.up.left")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.textMuted)
                    .opacity(isHovering ? 1 : 0)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(isHovering ? Theme.raised.opacity(0.6) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(Motion.feedback, value: isHovering)
    }

    private var metaLine: String {
        var parts: [String] = [probe.siteLabel]
        if let duration = probe.duration { parts.append(duration.durationClock) }
        return parts.joined(separator: " · ")
    }
}
