import Foundation
import Testing

// MARK: - Version reading

@Test func ytDlpVersionTextIsNormalised() {
    #expect(EngineUpdater.normalisedVersion("yt-dlp version 2026.12.11\n") == "2026.12.11")
    #expect(EngineUpdater.normalisedVersion("2026.12.11.153045\n") == "2026.12.11.153045")
    #expect(EngineUpdater.normalisedVersion("2026.12.11") == "2026.12.11")
}

// A proxy or a captive portal can answer with a page instead of the binary.
@Test func aPageIsNotAVersion() {
    #expect(EngineUpdater.normalisedVersion("<html><body>Not found</body></html>") == nil)
    #expect(EngineUpdater.normalisedVersion("") == nil)
    #expect(EngineUpdater.normalisedVersion("yt-dlp version unknown") == nil)
}

@Test func aLaterDateIsNewer() {
    #expect(EngineUpdater.isNewer("2026.12.11", than: "2026.12.10"))
    #expect(EngineUpdater.isNewer("2027.1.1", than: "2026.12.11"))
    #expect(!EngineUpdater.isNewer("2026.12.11", than: "2026.12.11"))
    #expect(!EngineUpdater.isNewer("2026.12.10", than: "2026.12.11"))
}

// A nightly build of the same day adds the time, so it is a later build.
@Test func aNightlyOfTheSameDayIsNewer() {
    #expect(EngineUpdater.isNewer("2026.12.11.153045", than: "2026.12.11"))
    #expect(!EngineUpdater.isNewer("2026.12.11", than: "2026.12.11.153045"))
}

// MARK: - Download address

@Test func theStableChannelAsksForTheStableBuild() {
    let stable = EngineUpdater.downloadURL(channel: "stable").absoluteString
    let nightly = EngineUpdater.downloadURL(channel: "nightly").absoluteString
    #expect(stable == "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_macos")
    #expect(nightly == "https://github.com/yt-dlp/yt-dlp-nightly-builds/releases/latest/download/yt-dlp_macos")
}

// The version is read from a small JSON answer before any build is downloaded.
@Test func theVersionQuestionUsesTheAPI() {
    #expect(EngineUpdater.latestAPI(channel: "stable").absoluteString
        == "https://api.github.com/repos/yt-dlp/yt-dlp/releases/latest")
    #expect(EngineUpdater.latestAPI(channel: "nightly").absoluteString
        == "https://api.github.com/repos/yt-dlp/yt-dlp-nightly-builds/releases/latest")
}

// MARK: - Which engine runs

/// A stand-in for yt-dlp: it answers `--version` with the version it was given.
private func fakeEngine(_ version: String) throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let file = folder.appendingPathComponent("yt-dlp")
    try "#!/bin/sh\necho \(version)\n".write(to: file, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    return file
}

@Test func aDownloadedEngineWinsOnlyWhenItIsNewer() throws {
    let bundled = try fakeEngine("2026.12.10").path
    let downloaded = try fakeEngine("2026.12.11").path
    #expect(BinaryManager.preferredYtDlp(bundled: bundled, downloaded: downloaded) == downloaded)
    #expect(BinaryManager.preferredYtDlp(bundled: downloaded, downloaded: bundled) == downloaded)
}

@Test func aMissingCopyFallsBackToTheOtherOne() throws {
    let bundled = try fakeEngine("2026.12.10").path
    let missing = FileManager.default.temporaryDirectory.appendingPathComponent("nope-\(UUID().uuidString)").path
    #expect(BinaryManager.preferredYtDlp(bundled: bundled, downloaded: missing) == bundled)
    #expect(BinaryManager.preferredYtDlp(bundled: missing, downloaded: bundled) == bundled)
    #expect(BinaryManager.preferredYtDlp(bundled: missing, downloaded: missing) == nil)
}

@Test func anEqualDownloadedEngineLosesToTheBundle() throws {
    let bundled = try fakeEngine("2026.12.11").path
    let downloaded = try fakeEngine("2026.12.11").path
    #expect(BinaryManager.preferredYtDlp(bundled: bundled, downloaded: downloaded) == bundled)
}
