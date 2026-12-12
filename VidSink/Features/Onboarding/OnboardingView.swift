import SwiftUI

/// First run: check the engine, choose a folder, allow banners. Three things, then out of the way.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var settings = model.settings

        VStack(alignment: .leading, spacing: Metric.gap24) {
            mark

            VStack(alignment: .leading, spacing: Metric.gap8) {
                Text("Download the video or the audio from a web page and keep it in a folder on this Mac")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("VidSink reads the link first, so you choose the quality before anything writes to disk.")
                    .font(TypeScale.body)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            engineSection
            folderSection

            HStack(alignment: .top, spacing: Metric.gap12) {
                Toggle(isOn: $settings.notifications) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tell me when a download finishes")
                            .font(TypeScale.body)
                            .foregroundStyle(Theme.textPrimary)
                        Text("A banner with Show in Finder, and a quiet sound")
                            .font(TypeScale.meta)
                            .foregroundStyle(Theme.textMuted)
                    }
                }
                .toggleStyle(.checkbox)
                Spacer(minLength: 0)
                SecondaryButton(title: "Allow banners", symbol: "bell") {
                    Task {
                        await VidSinkNotifications.requestAuthorization()
                        model.showToast("Banners are on if macOS allows them", kind: .info)
                    }
                }
            }

            Spacer(minLength: Metric.gap8)

            HStack(spacing: Metric.gap12) {
                Text("No account, no telemetry")
                    .font(TypeScale.meta)
                    .foregroundStyle(Theme.textMuted)
                Spacer(minLength: 0)
                PrimaryButton(title: "Start downloading") {
                    model.showOnboarding = false
                }
            }
        }
        .padding(Metric.gap32)
        .frame(width: 520)
        .background(Theme.page)
    }

    private var mark: some View {
        HStack(spacing: Metric.gap12) {
            VidSinkMark(size: 36)
            Text("VidSink")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
        }
    }

    private var engineSection: some View {
        PanelCard(padding: Metric.gap16) {
            VStack(alignment: .leading, spacing: Metric.gap12) {
                HStack(spacing: Metric.gap8) {
                    StatusDot(color: model.engineReady ? Theme.success : Theme.danger)
                    Text(model.engineReady ? "The download engine is ready" : "The download engine is missing")
                        .font(TypeScale.bodyMedium)
                        .foregroundStyle(Theme.textPrimary)
                    Spacer(minLength: 0)
                }
                HStack(spacing: Metric.gap24) {
                    engineRow("yt-dlp", version: model.ytDlpVersion)
                    engineRow("ffmpeg", version: model.ffmpegVersion)
                }
                if !model.engineReady {
                    VStack(alignment: .leading, spacing: Metric.gap8) {
                        Text("Install both tools with Homebrew, or drop the binaries into the app's engine folder, then check again.")
                            .font(TypeScale.meta)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("brew install yt-dlp ffmpeg")
                            .font(TypeScale.mono)
                            .foregroundStyle(Theme.textPrimary)
                            .padding(.horizontal, 8)
                            .frame(height: 26)
                            .background(
                                RoundedRectangle(cornerRadius: Radius.keycap, style: .continuous)
                                    .fill(Theme.raised)
                            )
                        SecondaryButton(title: "Check again", symbol: "arrow.clockwise") {
                            model.refreshEngineInfo()
                        }
                    }
                }
            }
        }
    }

    private func engineRow(_ name: String, version: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textMuted)
            Text(version ?? "Not found")
                .font(TypeScale.mono)
                .foregroundStyle(version == nil ? Theme.textMuted : Theme.textSecondary)
                .lineLimit(1)
        }
    }

    private var folderSection: some View {
        VStack(alignment: .leading, spacing: Metric.gap8) {
            Text("Downloads go to")
                .font(TypeScale.sectionLabel)
                .foregroundStyle(Theme.textMuted)
            HStack(spacing: Metric.gap8) {
                Image(systemName: "folder")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Theme.textMuted)
                Text(model.destinationLabel)
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: Metric.gap8)
                SecondaryButton(title: "Change…") {
                    model.chooseOutputFolder()
                }
            }
            .padding(.horizontal, Metric.gap12)
            .frame(height: 40)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(Theme.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            )
        }
    }
}
