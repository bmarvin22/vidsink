import SwiftUI
import AppKit

@main
struct VidSinkApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel.live()

    /// Debug snapshots can force an appearance without touching the user's setting.
    private var preferredScheme: ColorScheme? {
#if DEBUG
        if let raw = ProcessInfo.processInfo.environment["VIDSINK_SNAPSHOT_APPEARANCE"] {
            if raw == "light" { return .light }
            if raw == "dark" { return .dark }
        }
#endif
        return model.settings.appearance.colorScheme
    }

    var body: some Scene {
        WindowGroup(id: "main") {
            RootView()
                .environment(model)
                .frame(minWidth: 980, minHeight: 620)
                .preferredColorScheme(preferredScheme)
                .task {
                    AppServices.shared.model = model
                    await model.bootstrap()
                }
        }
        .defaultSize(width: 1180, height: 740)
        .windowResizability(.contentMinSize)
        .commands {
            VidSinkCommands(model: model)
        }

        Window("Extraction browser", id: "browser") {
            ExtractionBrowserView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 600)
        }
        .defaultSize(width: 1100, height: 760)

        MenuBarExtra(
            "VidSink",
            systemImage: "arrow.down.circle",
            isInserted: Binding(
                get: { model.settings.menuBarIcon },
                set: { model.settings.menuBarIcon = $0 }
            )
        ) {
            MenuBarPopover()
                .environment(model)
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Menus

struct VidSinkCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) { }

        CommandGroup(after: .pasteboard) {
            Button("Add link from clipboard") {
                model.handleIncomingText(NSPasteboard.general.string(forType: .string) ?? "")
            }
            .keyboardShortcut("v", modifiers: [.command, .shift])
            .disabled(model.isTextFieldFocused)
        }

        CommandMenu("Download") {
            Button("Focus the link field") {
                model.section = .downloads
                NotificationCenter.default.post(name: .vidsinkFocusURLField, object: nil)
            }
            .keyboardShortcut("n")
            Button("Start download") { model.requestDownload() }
                .keyboardShortcut(.return, modifiers: [.command])
                .disabled(!model.canDownload)
            Divider()
            Button("Pause all") { model.pauseAll() }
                .keyboardShortcut("p", modifiers: [.command, .shift])
            Button("Resume all") { model.resumeAll() }
            Button("Retry failed") { model.retryFailed() }
            Button("Clear finished") { model.clearCompleted() }
            Divider()
            Button("Open output folder") { model.openOutputFolder() }
            Button("Import links…") { model.importURLs() }
        }

        CommandGroup(replacing: .sidebar) {
            Button("Toggle inspector") {
                withAnimation(Motion.enter) { model.showInspector.toggle() }
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            Button("Downloads") { model.section = .downloads }
                .keyboardShortcut("1")
            Button("Queue") { model.section = .queue }
                .keyboardShortcut("2")
            Button("Library") { model.section = .library }
                .keyboardShortcut("3")
            Button("Settings") { model.section = .settings }
                .keyboardShortcut(",", modifiers: [.command])
        }

        CommandGroup(replacing: .help) {
            Button("VidSink help") { model.showOnboarding = true }
                .keyboardShortcut("/")
        }
    }
}
