import AppKit
import Foundation

// MARK: - Scripting surface (F-82, F-83)
//
// AppleScript drives VidSink through the app's own URL scheme, which needs no scripting
// dictionary and works from any language:
//
//     do shell script "open 'vidsink://add?url=' & quoted form of myUrl"
//     tell application "VidSink" to open location "vidsink://pauseAll"
//
// This file adds the Services menu entry: select a link in any app, then
// Services ▸ Add link to VidSink. Info.plist must declare the service under NSServices
// (NSMessage "addLink", send types public.plain-text) for macOS to list it.

@MainActor
enum VidSinkScripting {
    static func install() {
        NSRegisterServicesProvider(VidSinkServiceProvider(), "VidSink")
        NSUpdateDynamicServices()
    }
}

final class VidSinkServiceProvider: NSObject {
    @objc func addLink(_ pasteboard: NSPasteboard,
                       userData: String?,
                       error: AutoreleasingUnsafeMutablePointer<NSString>?) {
        guard let text = pasteboard.string(forType: .string) else {
            error?.pointee = "No link on the pasteboard" as NSString
            return
        }
        Task { @MainActor in
            AppServices.shared.model?.handleIncomingText(text)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
