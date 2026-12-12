import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct CookiesSitesSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        @Bindable var settings = model.settings

        VStack(alignment: .leading, spacing: Metric.gap24) {
            SettingsGroup(title: "Cookies") {
                SettingsRow(
                    label: "Use cookies from",
                    detail: "A signed-in session lets gated sites serve the video."
                ) {
                    SettingsPicker(selection: $settings.cookieSource, width: 200) {
                        ForEach(CookieSource.allCases) { source in
                            Text(source.title).tag(source)
                        }
                    }
                }
                if settings.cookieSource == .file {
                    SettingsPathRow(
                        label: "Cookie file",
                        path: settings.cookieFile,
                        detail: "Netscape cookie file. Read once, then closed."
                    ) {
                        chooseCookieFile()
                    }
                }
                if settings.cookieSource == .safari {
                    SettingsNote(text: "Safari cookies need Full Disk Access for VidSink in System Settings › Privacy & Security.")
                }
                if settings.cookieSource.isBrowser {
                    SettingsNote(text: "Quit the browser before a download if the cookie database is locked.")
                }
            }

            SettingsGroup(title: "Login browser") {
                SettingsRow(
                    label: "Open a signed-in session",
                    detail: "Sign in once in the built-in browser. VidSink reuses those cookies for downloads."
                ) {
                    SettingsButton(title: "Open browser", symbol: "globe") {
                        model.showBrowser = true
                        openWindow(id: "browser")
                    }
                }
                SettingsRow(label: "Cookie folder") {
                    SettingsButton(title: "Show in Finder", symbol: "folder") {
                        try? FileManager.default.createDirectory(at: AppPaths.cookies, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(AppPaths.cookies)
                    }
                }
            }

            SettingsGroup(title: "Sites") {
                SettingsRow(
                    label: "Player client",
                    detail: "The YouTube client yt-dlp imitates. Change it only when videos fail."
                ) {
                    SettingsPicker(selection: $settings.playerClient, width: 200) {
                        Text("Automatic").tag("default")
                        Text("Web").tag("web")
                        Text("Web Safari").tag("web_safari")
                        Text("iOS").tag("ios")
                        Text("Android").tag("android")
                        Text("TV").tag("tv")
                        Text("Mobile web").tag("mweb")
                    }
                }
                SettingsRow(
                    label: "Region and proxy",
                    detail: "One proxy for every request. Leave it empty unless a site is blocked."
                ) {
                    SettingsField(placeholder: "http://host:port", text: $settings.proxy, mono: true, width: 220)
                }
            }

            SettingsNote(text: "Cookie files are written with owner-only permissions and deleted when the download ends.")
        }
    }

    private func chooseCookieFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.plainText, .data]
        panel.prompt = "Use cookies"
        if panel.runModal() == .OK, let url = panel.url {
            model.settings.cookieFile = url.path
        }
    }
}
