import SwiftUI

/// Pick which videos of a playlist to download, and name the folder they land in.
struct PlaylistPickerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""

    private var allEntries: [PlaylistEntry] { model.playlistEntries }

    private var shownEntries: [PlaylistEntry] {
        let needle = query.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return allEntries }
        return allEntries.filter { ($0.title ?? $0.id).localizedCaseInsensitiveContains(needle) }
    }

    private var selectedCount: Int { model.playlistSelection.count }

    var body: some View {
        VStack(spacing: 0) {
            header
            Hairline()
            list
            Hairline()
            choiceBlock
            Hairline()
            folderField
            Hairline()
            footer
        }
        .frame(width: 620, height: 700)
        .glassSurface(cornerRadius: 0, fallback: Theme.page)
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: Metric.gap8) {
            HStack(alignment: .firstTextBaseline, spacing: Metric.gap12) {
                Text("Choose videos")
                    .font(TypeScale.screenTitle)
                    .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: Metric.gap8)
                Text("\(selectedCount) of \(allEntries.count)")
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
                    .monospacedDigit()
            }
            Text(model.probe?.playlistTitle ?? model.probe?.displayTitle ?? "Playlist")
                .font(TypeScale.body)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)

            HStack(spacing: Metric.gap12) {
                VidSinkSearchField(placeholder: "Filter videos", text: $query, maxWidth: 240)
                Button("Select all") { model.selectAllPlaylistEntries() }
                    .buttonStyle(.plain)
                    .font(TypeScale.bodyMedium)
                    .foregroundStyle(selectedCount == allEntries.count ? Theme.textMuted : Theme.accent)
                    .disabled(selectedCount == allEntries.count)
                Button("None") { model.clearPlaylistSelection() }
                    .buttonStyle(.plain)
                    .font(TypeScale.bodyMedium)
                    .foregroundStyle(selectedCount == 0 ? Theme.textMuted : Theme.accent)
                    .disabled(selectedCount == 0)
                Spacer(minLength: 0)
            }
            .padding(.top, Metric.gap4)
        }
        .padding(.horizontal, Metric.pagePadding)
        .padding(.top, Metric.gap24)
        .padding(.bottom, Metric.gap16)
    }

    // MARK: List

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(shownEntries.enumerated()), id: \.element.id) { offset, entry in
                        row(entry, number: entry.index ?? (offset + 1))
                            .id(entry.id)
                        Hairline()
                    }
                }
            }
            .scrollIndicators(.never)
            .onAppear {
                if let first = shownEntries.first { proxy.scrollTo(first.id, anchor: .top) }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func row(_ entry: PlaylistEntry, number: Int) -> some View {
        let isOn = model.playlistSelection.contains(entry.id)
        return Button {
            model.togglePlaylistEntry(entry)
        } label: {
            HStack(spacing: Metric.gap12) {
                CheckDot(isOn: isOn)
                ThumbnailView(url: entry.bestThumbnailURL, cornerRadius: 3)
                    .frame(width: 56, height: 32)
                Text("\(number)")
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
                    .monospacedDigit()
                    .frame(width: 24, alignment: .trailing)
                Text(entry.title ?? entry.id)
                    .font(TypeScale.body)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: Metric.gap12)
                Text(entry.duration.map(\.durationClock) ?? "–")
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
                    .monospacedDigit()
            }
            .padding(.horizontal, Metric.pagePadding)
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Type and quality

    private let videoCaps: [Int?] = [nil, 2160, 1440, 1080, 720, 480]
    private let audioRates = [128, 192, 256, 320]

    private var choiceBlock: some View {
        VStack(alignment: .leading, spacing: Metric.gap12) {
            HStack(spacing: Metric.gap12) {
                Text("Type")
                    .font(TypeScale.bodyMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 64, alignment: .leading)
                Picker("Type", selection: Binding(
                    get: { model.playlistAudioOnly },
                    set: { model.playlistAudioOnly = $0 }
                )) {
                    Text("Video").tag(false)
                    Text("Audio").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 160)
                Spacer(minLength: 0)
            }

            HStack(alignment: .top, spacing: Metric.gap12) {
                Text("Quality")
                    .font(TypeScale.bodyMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 64, alignment: .leading)
                    .padding(.top, 9)
                if model.playlistAudioOnly {
                    audioChoices
                } else {
                    videoChoices
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, Metric.pagePadding)
        .padding(.vertical, Metric.gap16)
    }

    private var videoChoices: some View {
        HStack(spacing: Metric.gap8) {
            ForEach(videoCaps, id: \.self) { cap in
                QualityPill(
                    option: QualityOption(
                        id: cap.map { "cap-\($0)" } ?? "cap-best",
                        kind: .video,
                        label: cap.map { "\($0)p" } ?? "Best",
                        detail: nil,
                        height: cap,
                        estimatedBytes: nil,
                        formatSelection: ""
                    ),
                    isSelected: model.playlistMaxHeight == cap
                ) {
                    model.playlistMaxHeight = cap
                }
            }
        }
    }

    private var audioChoices: some View {
        VStack(alignment: .leading, spacing: Metric.gap8) {
            HStack(spacing: Metric.gap8) {
                ForEach(AudioFormat.allCases) { format in
                QualityPill(
                    option: QualityOption(
                        id: "format-\(format.rawValue)",
                        kind: .audio,
                        label: format.title,
                        detail: nil,
                        height: nil,
                        estimatedBytes: nil,
                        formatSelection: ""
                    ),
                    isSelected: model.playlistAudioFormat == format
                    ) {
                        model.playlistAudioFormat = format
                    }
                }
            }
            HStack(spacing: Metric.gap8) {
                ForEach(audioRates, id: \.self) { rate in
                QualityPill(
                    option: QualityOption(
                        id: "rate-\(rate)",
                        kind: .audio,
                        label: "\(rate)k",
                        detail: nil,
                        height: nil,
                        estimatedBytes: nil,
                        formatSelection: ""
                    ),
                    isSelected: model.playlistAudioBitrate == rate
                    ) {
                        model.playlistAudioBitrate = rate
                    }
                }
            }
        }
    }

    // MARK: Folder

    private var folderField: some View {
        VStack(alignment: .leading, spacing: Metric.gap8) {
            HStack(spacing: Metric.gap12) {
                Text("Folder")
                    .font(TypeScale.bodyMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 64, alignment: .leading)
                TextField("", text: Binding(
                    get: { model.playlistFolderName },
                    set: { model.playlistFolderName = $0 }
                ), prompt: Text("Playlist"))
                .textFieldStyle(.roundedBorder)
                .font(TypeScale.body)
                Button("Use playlist name") { model.resetPlaylistFolderName() }
                    .buttonStyle(.plain)
                    .font(TypeScale.metaMedium)
                    .foregroundStyle(Theme.accent)
            }
            Text("Saves to \(model.destinationLabel)/\(model.playlistFolderSafeName)")
                .font(TypeScale.mono)
                .foregroundStyle(Theme.textMuted)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.leading, 76)
        }
        .padding(.horizontal, Metric.pagePadding)
        .padding(.vertical, Metric.gap16)
    }

    // MARK: Footer

    private var footerText: String {
        guard selectedCount > 0 else { return "No videos chosen" }
        let count = "\(selectedCount) \(selectedCount == 1 ? "video" : "videos")"
        let estimate = model.playlistEstimateText
        let tail = estimate.isEmpty ? "" : " · \(estimate)"
        return "\(count) · \(model.playlistChoiceSummary)\(tail)"
    }

    private var footer: some View {
        HStack(spacing: Metric.gap12) {
            Text(footerText)
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textMuted)
            Spacer(minLength: Metric.gap12)
            SecondaryButton(title: "Cancel") { dismiss() }
            PrimaryButton(title: selectedCount == 0
                          ? "Add videos"
                          : "Add \(selectedCount) \(selectedCount == 1 ? "video" : "videos")",
                          symbol: "arrow.down",
                          isEnabled: selectedCount > 0) {
                model.confirmPlaylistSelection()
            }
        }
        .padding(.horizontal, Metric.pagePadding)
        .frame(height: 64)
    }
}

// MARK: - Checkbox

private struct CheckDot: View {
    var isOn: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.keycap, style: .continuous)
                .fill(isOn ? Theme.accent : Color.clear)
            RoundedRectangle(cornerRadius: Radius.keycap, style: .continuous)
                .strokeBorder(isOn ? Color.clear : Theme.hairlineStrong, lineWidth: 1)
            if isOn {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Theme.primaryText)
            }
        }
        .frame(width: 16, height: 16)
    }
}
