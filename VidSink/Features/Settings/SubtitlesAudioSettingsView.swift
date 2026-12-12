import SwiftUI

struct SubtitlesAudioSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var newLanguage = ""

    private struct LanguageChoice: Identifiable {
        let code: String
        let name: String
        var id: String { code }
    }

    private let commonLanguages: [LanguageChoice] = [
        LanguageChoice(code: "en", name: "English"),
        LanguageChoice(code: "en-US", name: "English (US)"),
        LanguageChoice(code: "es", name: "Spanish"),
        LanguageChoice(code: "fr", name: "French"),
        LanguageChoice(code: "de", name: "German"),
        LanguageChoice(code: "it", name: "Italian"),
        LanguageChoice(code: "pt", name: "Portuguese"),
        LanguageChoice(code: "pt-BR", name: "Portuguese (Brazil)"),
        LanguageChoice(code: "nl", name: "Dutch"),
        LanguageChoice(code: "sv", name: "Swedish"),
        LanguageChoice(code: "da", name: "Danish"),
        LanguageChoice(code: "no", name: "Norwegian"),
        LanguageChoice(code: "fi", name: "Finnish"),
        LanguageChoice(code: "pl", name: "Polish"),
        LanguageChoice(code: "cs", name: "Czech"),
        LanguageChoice(code: "tr", name: "Turkish"),
        LanguageChoice(code: "ru", name: "Russian"),
        LanguageChoice(code: "uk", name: "Ukrainian"),
        LanguageChoice(code: "ar", name: "Arabic"),
        LanguageChoice(code: "he", name: "Hebrew"),
        LanguageChoice(code: "hi", name: "Hindi"),
        LanguageChoice(code: "ja", name: "Japanese"),
        LanguageChoice(code: "ko", name: "Korean"),
        LanguageChoice(code: "zh-Hans", name: "Chinese (Simplified)"),
        LanguageChoice(code: "zh-Hant", name: "Chinese (Traditional)"),
        LanguageChoice(code: "th", name: "Thai"),
        LanguageChoice(code: "vi", name: "Vietnamese"),
        LanguageChoice(code: "id", name: "Indonesian")
    ]

    var body: some View {
        @Bindable var settings = model.settings

        VStack(alignment: .leading, spacing: Metric.gap24) {
            SettingsGroup(title: "Subtitles") {
                SettingsToggleRow(
                    label: "Download subtitles",
                    detail: "Keep the captions the site publishes.",
                    isOn: $settings.subtitlesEnabled
                )
                languagesRow
                SettingsToggleRow(
                    label: "Include auto-generated captions",
                    detail: "Use machine captions when the site has no written ones.",
                    isOn: $settings.includeAutoCaptions
                )
                SettingsRow(label: "File format") {
                    SettingsPicker(selection: $settings.subtitleFormat, width: 160) {
                        ForEach(SubtitleFormat.allCases) { format in
                            Text(format.title).tag(format)
                        }
                    }
                }
                SettingsRow(
                    label: "Placement",
                    detail: "Embedding needs an MP4 or MKV result."
                ) {
                    SettingsPicker(selection: $settings.subtitleMode, width: 220) {
                        ForEach(SubtitleMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                }
                SettingsToggleRow(
                    label: "Subtitles only",
                    detail: "Download the caption files and skip the video.",
                    isOn: $settings.subtitlesOnly
                )
            }

            SettingsGroup(title: "Audio") {
                SettingsRow(label: "Format") {
                    SettingsPicker(selection: $settings.audioFormat, width: 160) {
                        ForEach(AudioFormat.allCases) { format in
                            Text(format.title).tag(format)
                        }
                    }
                }
                SettingsRow(
                    label: "Bitrate",
                    detail: "Higher is larger. 192 kbps suits music."
                ) {
                    SettingsPicker(selection: $settings.audioBitrate, width: 160) {
                        ForEach([64, 96, 128, 192, 256, 320], id: \.self) { value in
                            Text("\(value) kbps").tag(value)
                        }
                    }
                }
            }

            SettingsNote(text: "Languages are tried in this order. The first one the site offers is kept.")
        }
    }

    private var languagesRow: some View {
        @Bindable var settings = model.settings

        return SettingsRow(
            label: "Preferred languages",
            detail: "Add the codes the site uses, such as en or pt-BR."
        ) {
            VStack(alignment: .trailing, spacing: Metric.gap8) {
                HStack(spacing: Metric.gap4) {
                    ForEach(settings.subtitleLanguages, id: \.self) { code in
                        languageChip(code)
                    }
                    Menu {
                        ForEach(commonLanguages) { entry in
                            Button("\(entry.name) (\(entry.code))") {
                                add(entry.code)
                            }
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 24, height: 24)
                            .background(
                                RoundedRectangle(cornerRadius: Radius.keycap, style: .continuous)
                                    .fill(Theme.raised)
                            )
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Add a language")
                }
                HStack(spacing: Metric.gap8) {
                    SettingsField(placeholder: "Custom code", text: $newLanguage, mono: true, width: 120)
                    SettingsButton(
                        title: "Add",
                        isEnabled: !newLanguage.trimmingCharacters(in: .whitespaces).isEmpty
                    ) {
                        add(newLanguage)
                        newLanguage = ""
                    }
                }
            }
        }
    }

    private func languageChip(_ code: String) -> some View {
        HStack(spacing: Metric.gap4) {
            Text(code)
                .font(TypeScale.mono)
                .foregroundStyle(Theme.textPrimary)
            Button {
                model.settings.subtitleLanguages.removeAll { $0 == code }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(Theme.textMuted)
                    .frame(width: 14, height: 14)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Remove \(code)")
        }
        .padding(.horizontal, 6)
        .frame(height: 24)
        .background(
            RoundedRectangle(cornerRadius: Radius.keycap, style: .continuous)
                .fill(Theme.raised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.keycap, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1)
        )
    }

    private func add(_ code: String) {
        let trimmed = code.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !model.settings.subtitleLanguages.contains(trimmed) else { return }
        model.settings.subtitleLanguages.append(trimmed)
    }
}
