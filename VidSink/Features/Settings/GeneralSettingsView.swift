import SwiftUI

struct GeneralSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var settings = model.settings

        VStack(alignment: .leading, spacing: Metric.gap24) {
            SettingsGroup(title: "Startup") {
                SettingsToggleRow(
                    label: "Open at login",
                    detail: "Start VidSink when you sign in to this Mac.",
                    isOn: Binding(
                        get: { settings.launchAtLogin },
                        set: { model.setLaunchAtLogin($0) }
                    )
                )
                SettingsToggleRow(
                    label: "Menu bar item",
                    detail: "Show progress in the menu bar and keep VidSink one click away.",
                    isOn: $settings.menuBarIcon
                )
                SettingsToggleRow(
                    label: "Menu bar only",
                    detail: "Hide the Dock icon. VidSink lives in the menu bar, and the window opens from there.",
                    isOn: Binding(
                        get: { settings.menuBarOnly },
                        set: { model.setMenuBarOnly($0) }
                    )
                )
                SettingsToggleRow(
                    label: "Drop panel",
                    detail: "A small window that stays above other apps and takes a dropped link.",
                    isOn: Binding(
                        get: { settings.dropPanel },
                        set: { model.setDropPanelVisible($0) }
                    )
                )
            }

            SettingsGroup(title: "Alerts") {
                SettingsToggleRow(
                    label: "Notifications",
                    detail: "A banner when a download finishes or fails.",
                    isOn: $settings.notifications
                )
                SettingsRow(
                    label: "Notification permission",
                    detail: "macOS asks once. Ask again after a deny, or after reinstalling."
                ) {
                    SettingsButton(title: "Request") {
                        Task { await VidSinkNotifications.requestAuthorization() }
                    }
                }
                SettingsToggleRow(
                    label: "Sounds",
                    detail: "A short tone on success and on failure.",
                    isOn: $settings.sounds
                )
                SettingsToggleRow(
                    label: "Dock badge",
                    detail: "Show how many files finished in the last minute.",
                    isOn: $settings.dockBadge
                )
            }

            SettingsGroup(title: "While you work") {
                SettingsToggleRow(
                    label: "Resume the queue at launch",
                    detail: "Pick up unfinished downloads after a quit or a restart.",
                    isOn: $settings.autoResume
                )
                SettingsToggleRow(
                    label: "Download as soon as a link is pasted",
                    detail: "Skip the quality step and use the best format.",
                    isOn: $settings.autoDownloadOnPaste
                )
            }

            SettingsGroup(title: "Appearance") {
                SettingsRow(label: "Theme") {
                    SettingsPicker(selection: $settings.appearance) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                }
                SettingsRow(
                    label: "Downloads at once",
                    detail: "Three is a good default. More is faster on a fast connection."
                ) {
                    SettingsStepper(value: $settings.concurrency, range: 1...6)
                }
            }

            SettingsNote(text: "Links from the clipboard are offered, never started on their own, unless the toggle above is on.")
        }
    }
}
