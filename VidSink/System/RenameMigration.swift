import Foundation
import os

/// The app was called Downy until 1.3.0. This carries a user's queue, engine and settings into
/// VidSink once. It copies instead of moving, so the old app on the same Mac keeps working.
///
/// Every input is a parameter, so the tests can point it at temporary folders and a temporary
/// settings domain. A test must never touch the real settings of the person who runs the app.
enum RenameMigration {
    static let markerKey = "vidsink.migratedFromDowny"
    static let oldBundleID = "dev.downy.app"
    static let oldFolderName = "Downy"
    private static let log = Logger(subsystem: "dev.vidsink.app", category: "rename")

    /// Runs before any other start-up work, so the store and the settings are read after the copy.
    static func runIfNeeded(newKeys: [String] = [],
                            defaults: UserDefaults = .standard,
                            oldDomain: [String: Any]? = UserDefaults(suiteName: oldBundleID)?.dictionaryRepresentation(),
                            newSupport: URL = AppPaths.appSupport,
                            oldSupport: URL? = nil) {
        guard !defaults.bool(forKey: markerKey) else { return }
        let old = oldSupport
            ?? newSupport.deletingLastPathComponent().appendingPathComponent(oldFolderName, isDirectory: true)
        copyFolder(from: old, to: newSupport)
        if let oldDomain {
            copySettings(into: defaults, from: oldDomain, newKeys: newKeys)
        }
        defaults.set(true, forKey: markerKey)
        log.notice("Checked the old folder and settings once.")
    }

    /// The support folder holds the queue, the downloaded engine and the cookie files.
    /// Nothing is copied when the new folder already has a store, so a second start never wins.
    static func copyFolder(from old: URL, to new: URL) {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: new.appendingPathComponent("store.json").path) else { return }
        guard fm.fileExists(atPath: old.path),
              let entries = try? fm.contentsOfDirectory(at: old, includingPropertiesForKeys: nil) else {
            return
        }
        try? fm.createDirectory(at: new, withIntermediateDirectories: true)
        for entry in entries {
            let target = new.appendingPathComponent(entry.lastPathComponent)
            guard !fm.fileExists(atPath: target.path) else { continue }
            do {
                try fm.copyItem(at: entry, to: target)
            } catch {
                log.error("Could not copy \(entry.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Every setting survives: folder, engine channel, auto-update switch, appearance and the rest.
    /// A value the new app already has always wins.
    static func copySettings(into defaults: UserDefaults, from old: [String: Any], newKeys: [String]) {
        for newKey in newKeys {
            guard defaults.object(forKey: newKey) == nil else { continue }
            guard let oldKey = oldKey(for: newKey), let value = old[oldKey] else { continue }
            defaults.set(value, forKey: newKey)
        }
    }

    /// `vidsink.engine.channel` was `downy.engine.channel` in the old version.
    static func oldKey(for newKey: String) -> String? {
        let prefix = "vidsink."
        guard newKey.hasPrefix(prefix) else { return nil }
        return "downy." + newKey.dropFirst(prefix.count)
    }
}
