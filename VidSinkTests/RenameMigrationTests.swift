import Foundation
import Testing

/// Every test works in its own temporary folders and its own settings domain.
/// None of them can read or write the settings of the person who runs the app.
private func tempFolder() -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("vidsink-migration-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func tempDefaults() -> UserDefaults {
    UserDefaults(suiteName: "vidsink.tests.\(UUID().uuidString)")!
}

@Test func theOldFolderComesAcrossOnce() throws {
    let fm = FileManager.default
    let old = tempFolder()
    let new = tempFolder().appendingPathComponent("VidSink", isDirectory: true)
    try Data("{\"items\":[]}".utf8).write(to: old.appendingPathComponent("store.json"))
    try fm.createDirectory(at: old.appendingPathComponent("cookies"), withIntermediateDirectories: true)
    try Data("cookie".utf8).write(to: old.appendingPathComponent("cookies/probe.txt"))
    let defaults = tempDefaults()

    RenameMigration.runIfNeeded(defaults: defaults, oldDomain: nil, newSupport: new, oldSupport: old)

    #expect(fm.fileExists(atPath: new.appendingPathComponent("store.json").path))
    #expect(fm.fileExists(atPath: new.appendingPathComponent("cookies/probe.txt").path))
    #expect(defaults.bool(forKey: RenameMigration.markerKey))
}

@Test func aNewStoreIsNeverReplaced() throws {
    let fm = FileManager.default
    let old = tempFolder()
    let new = tempFolder()
    try Data("old".utf8).write(to: old.appendingPathComponent("store.json"))
    try Data("new".utf8).write(to: new.appendingPathComponent("store.json"))

    RenameMigration.runIfNeeded(defaults: tempDefaults(), oldDomain: nil, newSupport: new, oldSupport: old)

    let kept = try String(contentsOf: new.appendingPathComponent("store.json"), encoding: .utf8)
    #expect(kept == "new")
}

@Test func theSecondStartDoesNothing() throws {
    let fm = FileManager.default
    let old = tempFolder()
    let new = tempFolder()
    let defaults = tempDefaults()
    RenameMigration.runIfNeeded(defaults: defaults, oldDomain: nil, newSupport: new, oldSupport: old)
    try Data("later".utf8).write(to: old.appendingPathComponent("store.json"))

    RenameMigration.runIfNeeded(defaults: defaults, oldDomain: nil, newSupport: new, oldSupport: old)

    #expect(!fm.fileExists(atPath: new.appendingPathComponent("store.json").path))
}

@Test func settingsComeAcrossButTheNewValueWins() {
    let defaults = tempDefaults()
    defaults.set("already-set", forKey: "vidsink.subs.languages")
    let old: [String: Any] = [
        "downy.engine.channel": "nightly",
        "downy.output.folder": "/Users/test/Movies/Downy",
        "downy.subs.languages": "en,de",
        "unrelated.key": 1
    ]

    RenameMigration.copySettings(
        into: defaults,
        from: old,
        newKeys: ["vidsink.engine.channel", "vidsink.output.folder", "vidsink.subs.languages", "vidsink.engine.proxy"]
    )

    #expect(defaults.string(forKey: "vidsink.engine.channel") == "nightly")
    #expect(defaults.string(forKey: "vidsink.output.folder") == "/Users/test/Movies/Downy")
    #expect(defaults.string(forKey: "vidsink.subs.languages") == "already-set")
    #expect(defaults.object(forKey: "vidsink.engine.proxy") == nil)
    #expect(defaults.object(forKey: "unrelated.key") == nil)
}

@Test func theOldKeyOnlyMapsTheAppPrefix() {
    #expect(RenameMigration.oldKey(for: "vidsink.engine.channel") == "downy.engine.channel")
    #expect(RenameMigration.oldKey(for: "NSWindow Frame main") == nil)
}
