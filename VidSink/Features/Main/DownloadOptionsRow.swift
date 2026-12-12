import SwiftUI

/// Subtitles, playlist range, chapters, SponsorBlock, trim and the per-download overrides.
struct DownloadOptionsRow: View {
    @Environment(AppModel.self) private var model
    @State private var showLanguages = false
    @State private var showTrim = false
    @State private var showPlaylist = false
    @State private var showAdvanced = false

    private var subtitleLanguagesAvailable: Bool {
        guard let probe = model.probe else { return false }
        return !(probe.subtitleLanguages.isEmpty && probe.autoCaptionLanguages.isEmpty)
    }

    private var writeSubtitles: Binding<Bool> {
        Binding(
            get: { model.preset.writeSubtitles },
            set: { model.preset.writeSubtitles = $0 }
        )
    }

    private var chapters: Binding<Bool> {
        Binding(
            get: { model.preset.embedChapters },
            set: { model.preset.embedChapters = $0 }
        )
    }

    private var sponsorBlock: Binding<Bool> {
        Binding(
            get: { !model.preset.sponsorBlock.isEmpty },
            set: { model.preset.sponsorBlock = $0 ? ["sponsor"] : [] }
        )
    }

    private var trimIsSet: Bool {
        model.preset.trimRange != nil
    }

    private var playlistSummary: String {
        let total = model.playlistEntries.count
        let chosen = model.playlistSelection.count
        if chosen > 0, chosen < total { return "\(chosen) of \(total) videos" }
        return "Choose videos"
    }

    var body: some View {
        HStack(spacing: Metric.gap16) {
            optionToggle("Subtitles", isOn: writeSubtitles, disabled: !subtitleLanguagesAvailable)
            Button {
                showLanguages = true
            } label: {
                optionLabel(languageSummary, showsChevron: true)
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showLanguages, arrowEdge: .bottom) {
                SubtitleLanguagesPopover().environment(model)
            }

            if model.probe?.isPlaylist == true {
                if model.playlistEntries.isEmpty {
                    Button {
                        showPlaylist = true
                    } label: {
                        optionLabel(model.preset.playlistItems.isEmpty ? "Playlist" : "Items \(model.preset.playlistItems)", showsChevron: true)
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showPlaylist, arrowEdge: .bottom) {
                        PlaylistRangePopover().environment(model)
                    }
                } else {
                    Button {
                        model.openPlaylistPicker()
                    } label: {
                        optionLabel(playlistSummary, showsChevron: true)
                    }
                    .buttonStyle(.plain)
                    .help("Choose which videos of the playlist you want, and the folder they go in")
                }
            }

            optionToggle("Chapters", isOn: chapters, disabled: false)

            optionToggle("SponsorBlock", isOn: sponsorBlock, disabled: false)

            Button {
                showTrim = true
            } label: {
                optionLabel(trimIsSet ? "Trimmed" : "Trim", showsChevron: true, isActive: trimIsSet)
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showTrim, arrowEdge: .bottom) {
                TrimPopover().environment(model)
            }

            Spacer(minLength: Metric.gap8)

            Button {
                showAdvanced = true
            } label: {
                optionLabel("Advanced", showsChevron: true)
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showAdvanced, arrowEdge: .bottom) {
                AdvancedPopover().environment(model)
            }
        }
        .controlSize(.small)
    }

    private var languageSummary: String {
        let count = model.preset.subtitleLanguages.count
        guard count > 0 else { return "Languages" }
        if count == 1 { return model.preset.subtitleLanguages[0].uppercased() }
        return "\(count) languages"
    }

    private func optionToggle(_ title: String, isOn: Binding<Bool>, disabled: Bool) -> some View {
        OptionCheckbox(title: title, isOn: isOn.wrappedValue, isEnabled: !disabled) {
            isOn.wrappedValue.toggle()
        }
    }

    private func optionLabel(_ title: String, showsChevron: Bool, isActive: Bool = false) -> some View {
        HStack(spacing: 4) {
            if isActive { StatusDot(color: Theme.accent) }
            Text(title)
                .font(TypeScale.meta)
                .foregroundStyle(isActive ? Theme.textPrimary : Theme.textSecondary)
            if showsChevron {
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(Theme.textMuted)
            }
        }
        .contentShape(Rectangle())
    }
}

/// One small checkbox, drawn here so it matches the row at every weight of the ramp.
struct OptionCheckbox: View {
    var title: String
    var isOn: Bool
    var isEnabled: Bool = true
    var action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: Radius.keycap, style: .continuous)
                        .fill(isOn ? Theme.accent : Color.clear)
                    RoundedRectangle(cornerRadius: Radius.keycap, style: .continuous)
                        .strokeBorder(isOn ? Color.clear : (isHovering ? Theme.hairlineStrong : Theme.hairline), lineWidth: 1)
                    if isOn {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(Theme.primaryText)
                    }
                }
                .frame(width: 14, height: 14)
                Text(title)
                    .font(TypeScale.meta)
                    .foregroundStyle(isEnabled ? Theme.textSecondary : Theme.textMuted)
            }
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onHover { isHovering = $0 }
        .animation(Motion.feedback, value: isHovering)
    }
}

// MARK: - Subtitles

struct SubtitleLanguagesPopover: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var showAutomatic = true

    private var written: [String] {
        filter(model.probe?.subtitleLanguages ?? [])
    }

    private var automatic: [String] {
        filter(model.probe?.autoCaptionLanguages ?? [])
    }

    private func filter(_ codes: [String]) -> [String] {
        let sorted = codes.sorted()
        guard !query.isEmpty else { return sorted }
        return sorted.filter {
            $0.localizedCaseInsensitiveContains(query) || name(for: $0).localizedCaseInsensitiveContains(query)
        }
    }

    private func name(for code: String) -> String {
        Locale.current.localizedString(forLanguageCode: code)?.capitalized(with: .current) ?? code.uppercased()
    }

    private func isOn(_ code: String) -> Bool {
        model.preset.subtitleLanguages.contains(code)
    }

    private func toggle(_ code: String) {
        var langs = model.preset.subtitleLanguages
        if let index = langs.firstIndex(of: code) {
            langs.remove(at: index)
        } else {
            langs.append(code)
        }
        model.preset.subtitleLanguages = langs.sorted()
        model.preset.writeSubtitles = !langs.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metric.gap12) {
            TextField("", text: $query, prompt: Text("Find a language"))
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)

            if written.isEmpty && automatic.isEmpty {
                Text("This video has no subtitles")
                    .font(TypeScale.meta)
                    .foregroundStyle(Theme.textMuted)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: Metric.gap8) {
                        if !written.isEmpty {
                            groupLabel("Written")
                            ForEach(written, id: \.self) { code in
                                row(code: code, isAutomatic: false)
                            }
                        }
                        if !automatic.isEmpty {
                            groupLabel("Automatic")
                            ForEach(automatic.prefix(40), id: \.self) { code in
                                row(code: code, isAutomatic: true)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 240)
            }

            HStack {
                Text("Subtitles-only download")
                    .font(TypeScale.meta)
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { model.preset.subtitlesOnly },
                    set: { model.preset.subtitlesOnly = $0 }
                ))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
            }
        }
        .padding(Metric.gap12)
        .frame(width: 280)
    }

    private func groupLabel(_ text: String) -> some View {
        Text(text)
            .font(TypeScale.sectionLabel)
            .foregroundStyle(Theme.textMuted)
            .padding(.top, 2)
    }

    private func row(code: String, isAutomatic: Bool) -> some View {
        Button {
            toggle(code)
        } label: {
            HStack(spacing: Metric.gap8) {
                Image(systemName: isOn(code) ? "checkmark.square.fill" : "square")
                    .font(.system(size: 12))
                    .foregroundStyle(isOn(code) ? Theme.accent : Theme.textMuted)
                Text(name(for: code))
                    .font(TypeScale.body)
                    .foregroundStyle(Theme.textPrimary)
                if isAutomatic {
                    Text("auto")
                        .font(TypeScale.meta)
                        .foregroundStyle(Theme.textMuted)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Playlist range

struct PlaylistRangePopover: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Metric.gap8) {
            Text("Which items")
                .font(TypeScale.bodyMedium)
                .foregroundStyle(Theme.textPrimary)
            TextField("", text: Binding(
                get: { model.preset.playlistItems },
                set: { model.preset.playlistItems = $0 }
            ), prompt: Text("1-5, 8"))
            .textFieldStyle(.roundedBorder)
            .controlSize(.small)
            Text("Empty means every item. Example: 1-3,7")
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textMuted)
            Toggle(isOn: Binding(
                get: { model.preset.playlistSubfolder },
                set: { model.preset.playlistSubfolder = $0 }
            )) {
                Text("Put items in a folder named after the playlist")
                    .font(TypeScale.meta)
                    .foregroundStyle(Theme.textSecondary)
            }
            .toggleStyle(.checkbox)
        }
        .padding(Metric.gap12)
        .frame(width: 280)
    }
}

// MARK: - Trim

struct TrimPopover: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Metric.gap8) {
            Text("Download one section")
                .font(TypeScale.bodyMedium)
                .foregroundStyle(Theme.textPrimary)
            HStack(spacing: Metric.gap8) {
                TextField("", text: Binding(
                    get: { model.preset.trimStart },
                    set: { model.preset.trimStart = $0 }
                ), prompt: Text("0:30"))
                .textFieldStyle(.roundedBorder)
                .frame(width: 80)
                Text("to")
                    .font(TypeScale.meta)
                    .foregroundStyle(Theme.textMuted)
                TextField("", text: Binding(
                    get: { model.preset.trimEnd },
                    set: { model.preset.trimEnd = $0 }
                ), prompt: Text("2:10"))
                .textFieldStyle(.roundedBorder)
                .frame(width: 80)
            }
            .controlSize(.small)
            Text("Minutes and seconds. Leave a side empty to start at the top or run to the end.")
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            if model.preset.trimRange != nil {
                Button("Clear the section") {
                    model.preset.trimStart = ""
                    model.preset.trimEnd = ""
                }
                .buttonStyle(.plain)
                .font(TypeScale.meta)
                .foregroundStyle(Theme.accent)
            }
        }
        .padding(Metric.gap12)
        .frame(width: 280)
    }
}

// MARK: - Advanced per-download overrides

struct AdvancedPopover: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Metric.gap12) {
            row("Container") {
                Picker("", selection: Binding(
                    get: { model.preset.container },
                    set: { model.preset.container = $0; model.refreshQualityOptions() }
                )) {
                    ForEach(VideoContainer.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .frame(width: 110)
            }
            row("Codec") {
                Picker("", selection: Binding(
                    get: { model.preset.codec },
                    set: { model.preset.codec = $0; model.refreshQualityOptions() }
                )) {
                    ForEach(CodecPreference.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .frame(width: 130)
            }
            Hairline()
            toggle("Write a subtitle file next to the video", isOn: Binding(
                get: { !model.preset.embedSubtitles },
                set: { model.preset.embedSubtitles = !$0 }
            ))
            toggle("Embed the thumbnail", isOn: Binding(
                get: { model.preset.embedThumbnail },
                set: { model.preset.embedThumbnail = $0 }
            ))
            toggle("Write metadata", isOn: Binding(
                get: { model.preset.embedMetadata },
                set: { model.preset.embedMetadata = $0 }
            ))
        }
        .padding(Metric.gap12)
        .frame(width: 300)
    }

    private func row<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(label)
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: Metric.gap8)
            content()
        }
    }

    private func toggle(_ label: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(label)
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textSecondary)
        }
        .toggleStyle(.checkbox)
        .controlSize(.small)
    }
}
