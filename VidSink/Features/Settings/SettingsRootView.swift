import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, output, postprocessing, subtitles, cookies, advanced
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .output: "Output"
        case .postprocessing: "Postprocessing"
        case .subtitles: "Subtitles & audio"
        case .cookies: "Cookies & sites"
        case .advanced: "Advanced"
        }
    }

    var subtitle: String {
        switch self {
        case .general: "How VidSink starts, alerts and behaves while it runs."
        case .output: "Where finished files go and what they are called."
        case .postprocessing: "What happens to the file after the download ends."
        case .subtitles: "Caption languages and the audio track you keep."
        case .cookies: "Signed-in sessions for sites that need an account."
        case .advanced: "Engine paths, network limits and raw command-line flags."
        }
    }
}

struct SettingsRootView: View {
    @Environment(AppModel.self) private var model
    @State private var tab: SettingsTab

    init() {
        var initial = SettingsTab.general
#if DEBUG
        if let raw = ProcessInfo.processInfo.environment["VIDSINK_SNAPSHOT_SETTINGS_TAB"],
           let requested = SettingsTab(rawValue: raw) {
            initial = requested
        }
#endif
        _tab = State(initialValue: initial)
    }

    var body: some View {
        HStack(spacing: 0) {
            tabList
            Rectangle()
                .fill(Theme.hairline)
                .frame(width: 1)
            content
        }
        .background(Theme.page)
    }

    private var tabList: some View {
        VStack(alignment: .leading, spacing: Metric.gap2) {
            ForEach(SettingsTab.allCases) { item in
                Button {
                    tab = item
                } label: {
                    HStack(spacing: Metric.gap8) {
                        Circle()
                            .fill(item == tab ? Theme.accent : Color.clear)
                            .frame(width: 5, height: 5)
                        Text(item.title)
                            .font(TypeScale.body)
                            .foregroundStyle(item == tab ? Theme.textPrimary : Theme.textSecondary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .fill(item == tab ? Theme.raised : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(Metric.gap12)
        .frame(width: 196)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metric.gap24) {
                SettingsPageHeader(title: tab.title, subtitle: tab.subtitle)
                tabContent
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding(.horizontal, Metric.gap32)
            .padding(.vertical, Metric.gap24)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .id(tab)
    }

    @ViewBuilder
    private var tabContent: some View {
        switch tab {
        case .general: GeneralSettingsView()
        case .output: OutputSettingsView()
        case .postprocessing: PostprocessingSettingsView()
        case .subtitles: SubtitlesAudioSettingsView()
        case .cookies: CookiesSitesSettingsView()
        case .advanced: AdvancedSettingsView()
        }
    }
}
