import SwiftUI
import AppKit

struct PostprocessingSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var settings = model.settings

        VStack(alignment: .leading, spacing: Metric.gap24) {
            SettingsGroup(title: "After the download") {
                SettingsRow(
                    label: "Action",
                    detail: "Remuxing keeps the picture as it is. Converting re-encodes it."
                ) {
                    SettingsPicker(selection: $settings.postAction, width: 240) {
                        ForEach(PostAction.allCases) { action in
                            Text(action.title).tag(action)
                        }
                    }
                }
                SettingsToggleRow(
                    label: "Hardware encoding",
                    detail: "Use the Apple video encoder when a file has to be converted.",
                    isOn: $settings.hardwareEncode
                )
            }

            SettingsGroup(title: "Metadata") {
                SettingsToggleRow(
                    label: "Thumbnail",
                    detail: "Write the cover art into the file.",
                    isOn: $settings.embedThumbnail
                )
                SettingsToggleRow(
                    label: "Title, artist and date",
                    detail: "Keep the site's metadata in the file.",
                    isOn: $settings.embedMetadata
                )
                SettingsToggleRow(
                    label: "Chapters",
                    detail: "Use the chapters the site publishes.",
                    isOn: $settings.embedChapters
                )
            }

            SettingsGroup(title: "Files") {
                SettingsToggleRow(
                    label: "Keep the original file",
                    detail: "Store the untouched download in an originals folder next to the result.",
                    isOn: $settings.keepOriginal
                )
            }

            SettingsGroup(title: "Custom script") {
                SettingsPathRow(
                    label: "Script",
                    path: settings.scriptPath,
                    detail: "Runs after a successful download. The file path is the last argument."
                ) {
                    chooseScript()
                }
                if !settings.scriptPath.isEmpty {
                    SettingsRow(label: "Clear the script") {
                        SettingsButton(title: "Remove") {
                            settings.scriptPath = ""
                        }
                    }
                }
            }

            SettingsNote(text: "A failed conversion never deletes the download. The queue keeps the file and offers Retry.")
        }
    }

    private func chooseScript() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Use script"
        if panel.runModal() == .OK, let url = panel.url {
            model.settings.scriptPath = url.path
        }
    }
}
