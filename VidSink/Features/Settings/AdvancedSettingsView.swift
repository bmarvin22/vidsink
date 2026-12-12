import SwiftUI
import AppKit

struct AdvancedSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var showResetConfirm = false

    var body: some View {
        @Bindable var settings = model.settings

        VStack(alignment: .leading, spacing: Metric.gap24) {
            SettingsGroup(title: "Engine") {
                SettingsRow(
                    label: "yt-dlp",
                    detail: "\(model.binaries.ytDlp.path) · \(model.engineSource)"
                ) {
                    HStack(spacing: Metric.gap8) {
                        MetaValue(text: model.ytDlpVersion ?? "Not found", tint: model.engineReady ? Theme.textSecondary : Theme.danger)
                        SettingsButton(title: "Choose") { chooseBinary(.ytDlp) }
                        SettingsButton(title: "Check") { model.refreshEngineInfo() }
                    }
                }
                SettingsRow(
                    label: "ffmpeg",
                    detail: model.binaries.ffmpeg?.path ?? "Not found. Conversions stay off."
                ) {
                    HStack(spacing: Metric.gap8) {
                        MetaValue(text: model.ffmpegVersion ?? "Not found", tint: model.ffmpegVersion == nil ? Theme.danger : Theme.textSecondary)
                        SettingsButton(title: "Choose") { chooseBinary(.ffmpeg) }
                    }
                }
                SettingsRow(
                    label: "Update engine",
                    detail: updateDetail
                ) {
                    HStack(spacing: Metric.gap8) {
                        if model.engineUpdate == .working {
                            ProgressView()
                                .controlSize(.small)
                        }
                        SettingsButton(title: "Update now") {
                            Task { await model.updateEngine() }
                        }
                        if model.hasDownloadedEngine {
                            SettingsButton(title: "Use bundled") { model.useBundledEngine() }
                        }
                    }
                    .disabled(model.engineUpdate == .working)
                }
                SettingsRow(label: "Update channel", detail: "Nightly builds fix broken sites first and break more often.") {
                    SettingsPicker(selection: $settings.engineChannel, width: 160) {
                        Text("Stable").tag("stable")
                        Text("Nightly").tag("nightly")
                    }
                }
                SettingsToggleRow(
                    label: "Update the engine automatically",
                    detail: "Checked each time VidSink opens, and installed when the queue is empty.",
                    isOn: $settings.autoUpdateEngine
                )
            }

            SettingsGroup(title: "Network") {
                SettingsRow(
                    label: "Global throttle",
                    detail: "0 means no limit. Applies to every active download."
                ) {
                    HStack(spacing: Metric.gap8) {
                        SettingsNumberField(placeholder: "0", value: $settings.throttleKBps)
                        Text("KB/s")
                            .font(TypeScale.mono)
                            .foregroundStyle(Theme.textMuted)
                    }
                }
                SettingsRow(
                    label: "Delay between downloads",
                    detail: "A pause keeps sites from rate-limiting a long queue."
                ) {
                    SettingsStepper(value: $settings.delaySeconds, range: 0...60, suffix: " s")
                }
                SettingsRow(label: "Retries") {
                    SettingsStepper(value: $settings.retries, range: 0...10)
                }
                SettingsRow(
                    label: "Fragments at once",
                    detail: "Higher is faster on segmented streams, and heavier on the site."
                ) {
                    SettingsStepper(value: $settings.fragmentConcurrency, range: 1...16)
                }
                SettingsRow(
                    label: "Maximum height",
                    detail: "Quality pills above this are not offered."
                ) {
                    SettingsPicker(selection: $settings.maxHeight, width: 160) {
                        Text("2160p").tag(2160)
                        Text("1440p").tag(1440)
                        Text("1080p").tag(1080)
                        Text("720p").tag(720)
                        Text("480p").tag(480)
                    }
                }
                SettingsRow(label: "Preferred codec") {
                    SettingsPicker(selection: $settings.preferCodec, width: 180) {
                        ForEach(CodecPreference.allCases) { codec in
                            Text(codec.title).tag(codec)
                        }
                    }
                }
                SettingsToggleRow(
                    label: "Prefer HDR when available",
                    detail: "Only used when the file is not converted.",
                    isOn: $settings.preferHDR
                )
            }

            SettingsGroup(title: "Command line") {
                SettingsRow(
                    label: "Extra yt-dlp arguments",
                    detail: "Split on spaces and passed as separate arguments, never through a shell."
                ) {
                    SettingsField(placeholder: "--no-mtime", text: $settings.customYtDlpArgs, mono: true, width: 260)
                }
                SettingsRow(
                    label: "Extra ffmpeg arguments",
                    detail: "Added before the output path of every conversion."
                ) {
                    SettingsField(placeholder: "-movflags +faststart", text: $settings.customFfmpegArgs, mono: true, width: 260)
                }
            }

            SettingsGroup(title: "Maintenance") {
                SettingsRow(label: "Logs", detail: "Kept for seven days.") {
                    SettingsButton(title: "Open logs", symbol: "doc.text") {
                        model.revealLogFile()
                    }
                }
                SettingsRow(
                    label: "Reset settings",
                    detail: "Returns every tab to its default. Files already downloaded are not touched."
                ) {
                    SettingsButton(title: "Reset") { showResetConfirm = true }
                }
            }

            HStack(spacing: Metric.gap8) {
                StatusDot(color: model.engineReady ? Theme.success : Theme.danger)
                Text(footer)
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
            }
        }
        .confirmationDialog(
            "Reset every setting to its default?",
            isPresented: $showResetConfirm,
            titleVisibility: .visible
        ) {
            Button("Reset settings", role: .destructive) {
                resetAll()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("The destination folder returns to Movies/VidSink. Downloads on disk stay where they are.")
        }
    }

    private var updateDetail: String {
        switch model.engineUpdate {
        case .idle:
            model.hasDownloadedEngine
                ? "Downloads a newer yt-dlp when GitHub has one. No reinstall of VidSink."
                : "Downloads the latest yt-dlp from GitHub. No reinstall of VidSink."
        case .working:
            "Downloading yt-dlp…"
        case .current(let version):
            "Up to date: \(version)."
        case .updated(let version):
            "Updated to \(version). The next download uses it."
        case .failed(let message):
            message
        }
    }

    private var footer: String {
        var parts: [String] = []
        if let version = model.ytDlpVersion { parts.append("yt-dlp \(version)") }
        if let ffmpeg = model.ffmpegVersion { parts.append("ffmpeg \(ffmpeg)") }
        parts.append(model.engineReady ? "ready" : "engine missing")
        return parts.joined(separator: " · ")
    }

    private enum BinaryChoice { case ytDlp, ffmpeg }

    private func chooseBinary(_ choice: BinaryChoice) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Use this binary"
        if panel.runModal() == .OK, let url = panel.url {
            switch choice {
            case .ytDlp: model.settings.ytDlpPath = url.path
            case .ffmpeg: model.settings.ffmpegPath = url.path
            }
            model.refreshEngineInfo()
        }
    }

    /// The spec defaults (§8). Written through the store so each change persists at once.
    private func resetAll() {
        let settings = model.settings
        model.setLaunchAtLogin(false)
        model.setMenuBarOnly(false)
        settings.menuBarIcon = false
        settings.notifications = true
        settings.sounds = true
        settings.dockBadge = true
        settings.autoResume = true
        settings.autoDownloadOnPaste = false
        settings.appearance = .system

        settings.outputFolder = AppPaths.defaultDestination.path
        settings.filenameTemplate = "%(title)s.%(ext)s"
        settings.playlistSubfolder = true
        settings.numberPlaylistFiles = true
        settings.confirmDestination = false
        settings.duplicatePolicy = .ask

        settings.postAction = .remuxMP4
        settings.hardwareEncode = true
        settings.embedThumbnail = true
        settings.embedMetadata = true
        settings.embedChapters = false
        settings.keepOriginal = false
        settings.scriptPath = ""

        settings.subtitlesEnabled = true
        settings.subtitleLanguages = ["en"]
        settings.includeAutoCaptions = true
        settings.subtitleFormat = .srt
        settings.subtitleMode = .embed
        settings.subtitlesOnly = false
        settings.audioFormat = .mp3
        settings.audioBitrate = 192

        settings.cookieSource = .off
        settings.cookieFile = ""

        settings.ytDlpPath = ""
        settings.ffmpegPath = ""
        settings.engineChannel = "stable"
        settings.autoUpdateEngine = true
        settings.proxy = ""
        settings.maxHeight = 2160
        settings.preferCodec = .any
        settings.preferHDR = true
        settings.playerClient = "default"

        settings.concurrency = 2
        settings.throttleKBps = 0
        settings.delaySeconds = 3
        settings.retries = 3
        settings.fragmentConcurrency = 1
        settings.chunkSize = ""

        settings.customYtDlpArgs = ""
        settings.customFfmpegArgs = ""

        model.refreshEngineInfo()
        model.refreshQualityOptions()
        model.updateDiskFree()
        model.showToast("Settings reset", kind: .success)
    }
}
