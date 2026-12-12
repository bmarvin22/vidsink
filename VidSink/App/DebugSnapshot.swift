#if DEBUG
import AppKit

/// Development aid: with `VIDSINK_SNAPSHOT=/path.png` the app draws its own window to a file
/// and quits. Used to review layout without screen-recording permission.
enum DebugSnapshot {
    static func captureIfRequested() {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["VIDSINK_SNAPSHOT"] else { return }
        let delay = Double(environment["VIDSINK_SNAPSHOT_DELAY"] ?? "") ?? 6
        let appearance = environment["VIDSINK_SNAPSHOT_APPEARANCE"]
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            let mainWindow = NSApp.windows.first { $0.isVisible && $0.contentView != nil && $0.contentView!.bounds.width > 400 }
            // VIDSINK_SNAPSHOT_WINDOW=sheet captures an attached sheet, which is its own window.
            // VIDSINK_SNAPSHOT_WINDOW=drop captures the small drop panel.
            let requested = environment["VIDSINK_SNAPSHOT_WINDOW"]
            let dropPanel = NSApp.windows.first { $0.isVisible && $0.frame.width > 100 && $0.frame.width < 400 }
            let window = (requested == "sheet" ? mainWindow?.attachedSheet : nil)
                ?? (requested == "drop" ? dropPanel : nil)
                ?? mainWindow
                ?? NSApp.windows.first
            if appearance == "light" {
                window?.appearance = NSAppearance(named: .aqua)
            } else if appearance == "dark" {
                window?.appearance = NSAppearance(named: .darkAqua)
            }
            window?.displayIfNeeded()
            if let view = window?.contentView,
               let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                if let data = rep.representation(using: .png, properties: [:]) {
                    try? data.write(to: URL(fileURLWithPath: path))
                    print("snapshot written to \(path) \(rep.pixelsWide)x\(rep.pixelsHigh)")
                }
            } else {
                print("snapshot failed: no window")
            }
            NSApp.terminate(nil)
        }
    }
}
#endif
