import AppKit
import SwiftUI
import os

/// Bridges AppKit events VidSink needs: URL scheme, services, activation, termination.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let log = Logger(subsystem: "dev.vidsink.app", category: "app")
    private let notificationDelegate = NotificationDelegate()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        if ProcessInfo.processInfo.isRunningTests {
            log.info("Test host launched")
            return
        }
        UNUserNotificationCenterBridge.install(delegate: notificationDelegate)
        VidSinkNotifications.registerCategories()
        Task { await VidSinkNotifications.requestAuthorization() }
        // Read the setting straight from disk: the model is not handed over until the window loads.
        let menuBarOnly = UserDefaults.standard.bool(forKey: SettingKey.menuBarOnly.rawValue)
        NSApp.setActivationPolicy(menuBarOnly ? .accessory : .regular)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            guard let model = AppServices.shared.model else { continue }
            if url.isFileURL {
                model.handleIncomingURL(url)
            } else if url.scheme == "vidsink" {
                URLSchemeRouter.handle(url, model: model)
            } else if url.scheme == "http" || url.scheme == "https" {
                model.handleIncomingText(url.absoluteString)
            }
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        AppServices.shared.model?.refreshClipboardIfChanged()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        ProcessInfo.processInfo.isRunningTests
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            for window in sender.windows where window.canBecomeMain {
                window.makeKeyAndOrderFront(nil)
            }
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppServices.shared.model?.shutdown()
    }
}

extension ProcessInfo {
    /// True while the unit-test bundle drives the app.
    var isRunningTests: Bool {
        environment["XCTestConfigurationFilePath"] != nil || environment["XCTestBundlePath"] != nil
    }
}

/// Holds the model for AppKit callbacks. Set once by the app's root view.
@MainActor
final class AppServices {
    static let shared = AppServices()
    weak var model: AppModel?
}

import UserNotifications

private enum UNUserNotificationCenterBridge {
    static func install(delegate: NotificationDelegate) {
        UNUserNotificationCenter.current().delegate = delegate
    }
}

// MARK: - vidsink:// URL scheme (F-80)

enum URLSchemeRouter {
    @MainActor
    static func handle(_ url: URL, model: AppModel) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let host = components.host ?? components.path.replacingOccurrences(of: "/", with: "")
        let items = components.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first { $0.name == name }?.value
        }

        switch host {
        case "add":
            guard let raw = value("url"), CanonicalURL.isWebURL(raw) else { return }
            if let dest = value("dest"), dest.hasPrefix("/"), FileManager.default.isWritableFile(atPath: dest) {
                model.settings.outputFolder = dest
            }
            if value("audioOnly") == "1" || value("quality") == "audio" {
                var option = QualityOption(id: "audio", kind: .audio, label: "Audio", detail: nil, height: nil,
                                           estimatedBytes: nil, formatSelection: "bestaudio/best")
                option.available = true
                model.enqueue(url: raw, quality: option)
            } else if let quality = value("quality"), let height = Int(quality) {
                var option = QualityOption(id: "video-\(height)", kind: .video, label: "\(height)p", detail: nil,
                                           height: height, estimatedBytes: nil,
                                           formatSelection: "bv*[height<=\(height)]+ba/b[height<=\(height)]")
                option.available = true
                model.enqueue(url: raw, quality: option)
            } else {
                model.enqueue(url: raw)
            }
            model.section = .queue
        case "pauseAll":
            model.pauseAll()
        case "resumeAll":
            model.resumeAll()
        case "retryFailed":
            model.retryFailed()
        case "open":
            switch value("section") {
            case "queue": model.section = .queue
            case "library": model.section = .library
            case "settings": model.section = .settings
            default: model.section = .downloads
            }
        default:
            break
        }
        NSApp.activate(ignoringOtherApps: true)
    }
}
