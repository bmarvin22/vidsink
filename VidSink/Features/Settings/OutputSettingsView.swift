import SwiftUI
import AppKit

struct OutputSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var showTokens = false

    var body: some View {
        @Bindable var settings = model.settings

        VStack(alignment: .leading, spacing: Metric.gap24) {
            SettingsGroup(title: "Location") {
                SettingsPathRow(
                    label: "Save to",
                    path: settings.outputFolder,
                    detail: freeSpaceNote
                ) {
                    model.chooseOutputFolder()
                }
                SettingsRow(label: "Open the folder") {
                    SettingsButton(title: "Show in Finder", symbol: "folder") {
                        model.openOutputFolder()
                    }
                }
            }

            SettingsGroup(title: "Filenames") {
                SettingsRow(label: "Template", detail: "Each token becomes part of the file name.") {
                    HStack(spacing: Metric.gap8) {
                        SettingsField(
                            placeholder: "%(title)s.%(ext)s",
                            text: $settings.filenameTemplate,
                            mono: true,
                            width: 280
                        )
                        Button {
                            showTokens.toggle()
                        } label: {
                            Image(systemName: "questionmark.circle")
                                .font(.system(size: 13, weight: .regular))
                                .foregroundStyle(Theme.textMuted)
                                .frame(width: 26, height: 26)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Token help")
                        .popover(isPresented: $showTokens, arrowEdge: .bottom) {
                            tokenHelp
                        }
                    }
                }
                SettingsRow(label: "Preview", detail: "Shown with the link on the Downloads screen.") {
                    Text(FilenameTemplate.preview(settings.filenameTemplate, for: model.probe))
                        .font(TypeScale.mono)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 360, alignment: .trailing)
                }
                SettingsToggleRow(
                    label: "Playlist subfolder",
                    detail: "Put the items of a playlist in a folder named after it.",
                    isOn: $settings.playlistSubfolder
                )
                SettingsToggleRow(
                    label: "Number playlist files",
                    detail: "Start each name with its place in the playlist, as in 07 - Title.mp4, so the folder sorts in order.",
                    isOn: $settings.numberPlaylistFiles
                )
            }

            SettingsGroup(title: "Before a download") {
                SettingsToggleRow(
                    label: "Confirm the destination",
                    detail: "Ask for a folder and a file name every time.",
                    isOn: $settings.confirmDestination
                )
                SettingsRow(
                    label: "Duplicate link",
                    detail: "What to do when the same link is already in the library."
                ) {
                    SettingsPicker(selection: $settings.duplicatePolicy) {
                        ForEach(DuplicatePolicy.allCases) { policy in
                            Text(policy.title).tag(policy)
                        }
                    }
                }
            }
        }
    }

    private var freeSpaceNote: String? {
        guard let free = model.diskFree else { return nil }
        return "\(free.byteSizeLabel) free on that volume"
    }

    private var tokenHelp: some View {
        VStack(alignment: .leading, spacing: Metric.gap8) {
            Text("Tokens")
                .font(TypeScale.cardTitle)
                .foregroundStyle(Theme.textPrimary)
            VStack(alignment: .leading, spacing: Metric.gap4) {
                ForEach(0..<FilenameTemplate.tokens.count, id: \.self) { index in
                    let entry = FilenameTemplate.tokens[index]
                    HStack(alignment: .firstTextBaseline, spacing: Metric.gap12) {
                        Text(entry.token)
                            .font(TypeScale.mono)
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 140, alignment: .leading)
                        Text(entry.description)
                            .font(TypeScale.meta)
                            .foregroundStyle(Theme.textMuted)
                    }
                }
            }
            Text("Unknown tokens are left for yt-dlp to fill.")
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textMuted)
                .padding(.top, Metric.gap4)
        }
        .padding(Metric.gap16)
        .frame(width: 380)
    }
}
