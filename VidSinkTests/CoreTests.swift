import Foundation
import Testing

@Test func canonicalURLStripsTracking() {
    let raw = "https://www.YouTube.com/watch?v=abc123&utm_source=x&t=42#frag"
    #expect(CanonicalURL.normalize(raw) == "https://youtube.com/watch?v=abc123")
}

@Test func shortYoutubeLinkMatchesWatchLink() {
    let short = CanonicalURL.normalize("https://youtu.be/abc123?si=xyz")
    let full = CanonicalURL.normalize("https://youtube.com/watch?v=abc123")
    #expect(short == full)
}

@Test func templateSanitizeStripsIllegalCharacters() {
    let name = FilenameTemplate.sanitize("A/B: C\\D")
    #expect(!name.contains("/"))
    #expect(!name.contains(":"))
    #expect(!name.contains("\\"))
}

@Test func playlistFolderNamesStayReadableAndSafe() {
    #expect(PlaylistFolder.sanitize("  My/Mix: 2024  ") == "My-Mix - 2024")
    #expect(PlaylistFolder.sanitize("../Escape") == "Escape")
    #expect(PlaylistFolder.sanitize("...hidden") == "hidden")
    #expect(PlaylistFolder.sanitize("   ") == PlaylistFolder.fallback)
    #expect(PlaylistFolder.sanitize(String(repeating: "a", count: 120)).count == 80)
}

@Test func playlistEstimateFollowsTheCapAndTheMissingDurations() {
    let durations: [Double?] = [120, 120, nil]
    let low = PlaylistEstimate.bytes(durations: durations, height: 480, audioOnly: false, audioKbps: 192)
    let high = PlaylistEstimate.bytes(durations: durations, height: 1080, audioOnly: false, audioKbps: 192)
    let audio = PlaylistEstimate.bytes(durations: durations, height: nil, audioOnly: true, audioKbps: 192)
    #expect(low > 0)
    #expect(high > low)
    #expect(audio < low)
    #expect(PlaylistEstimate.bytes(durations: [nil, nil], height: 720, audioOnly: false, audioKbps: 192) == 0)
    #expect(!PlaylistEstimate.text(high).isEmpty)
}

@Test func playlistFolderNumbersASecondCopy() throws {
    let parent = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: parent) }
    try FileManager.default.createDirectory(at: parent.appendingPathComponent("Mix"), withIntermediateDirectories: true)
    #expect(PlaylistFolder.unique("Mix", in: parent) == "Mix 2")
    #expect(PlaylistFolder.unique("Other", in: parent) == "Other")
}
