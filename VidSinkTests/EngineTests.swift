import Foundation
import Testing

private func probe(_ json: String) throws -> MediaProbe {
    try JSONDecoder().decode(MediaProbe.self, from: Data(json.utf8))
}

private let youtubeLike = """
{
  "id": "abc123",
  "title": "A test video",
  "duration": 120,
  "webpage_url": "https://www.youtube.com/watch?v=abc123",
  "formats": [
    {"format_id": "137", "height": 1080, "width": 1920, "vcodec": "avc1.640028", "acodec": "none", "fps": 30, "tbr": 4200},
    {"format_id": "248", "height": 1080, "width": 1920, "vcodec": "vp9", "acodec": "none", "fps": 30, "tbr": 3600},
    {"format_id": "399", "height": 1080, "width": 1920, "vcodec": "av01.0.08M.08", "acodec": "none", "fps": 30, "tbr": 3000},
    {"format_id": "313", "height": 2160, "width": 3840, "vcodec": "vp9", "acodec": "none", "fps": 60, "tbr": 20000},
    {"format_id": "401", "height": 2160, "width": 3840, "vcodec": "av01.0.12M.08", "acodec": "none", "fps": 60, "tbr": 18000},
    {"format_id": "140", "vcodec": "none", "acodec": "mp4a.40.2", "abr": 128},
    {"format_id": "251", "vcodec": "none", "acodec": "opus", "abr": 160}
  ]
}
"""

@Test func qualityOptionsOfferBestThenHeightsThenAudio() throws {
    let options = FormatSelector.options(for: try probe(youtubeLike))
    #expect(options.first?.id == "best")
    #expect(options.first?.detail == "2160p")
    #expect(options.last?.kind == .audio)
    #expect(options.contains { $0.id == "video-1080" })
}

// A 3840×1620 upload: the site calls it 2160p even though the height is 1620.
private let letterboxed = """
{
  "id": "k9",
  "title": "Wide",
  "duration": 213,
  "formats": [
    {"format_id": "401", "height": 1620, "width": 3840, "vcodec": "av01.0.12M.08", "acodec": "none", "format_note": "2160p", "fps": 25},
    {"format_id": "400", "height": 1080, "width": 2560, "vcodec": "av01.0.12M.08", "acodec": "none", "format_note": "1440p", "fps": 25},
    {"format_id": "399", "height": 810, "width": 1920, "vcodec": "av01.0.08M.08", "acodec": "none", "format_note": "1080p", "fps": 25},
    {"format_id": "140", "vcodec": "none", "acodec": "mp4a.40.2", "abr": 129}
  ]
}
"""

@Test func qualityNamesComeFromTheSiteNotTheRawHeight() throws {
    let options = FormatSelector.options(for: try probe(letterboxed))
    #expect(options.first?.detail == "2160p")
    #expect(options.first?.tierLabel == "2160p")
    #expect(options.first { $0.id == "video-1080" }?.label == "1440p")
    #expect(options.first { $0.id == "video-810" }?.label == "1080p")
    // The pill name must not change which format gets picked.
    #expect(options.first?.formatSelection.hasPrefix("401+") == true)
}

@Test func selectionPrefersCodecsMacOSCanPlay() throws {
    let model = try probe(youtubeLike)
    let best = FormatSelector.options(for: model).first
    let selection = try #require(best?.formatSelection)
    // 2160p AV1 is playable; VP9 in MP4 is not, so 401 must come before 313.
    #expect(selection.hasPrefix("401+"))
    #expect(!selection.hasPrefix("313+"))
}

@Test func selectionUsesBestAudioTrack() throws {
    let model = try probe(youtubeLike)
    let option = try #require(FormatSelector.options(for: model).first { $0.id == "video-1080" })
    #expect(option.formatSelection.contains("+251") || option.formatSelection.contains("+140"))
}

// One video, four languages: the Spanish dub is louder than the English recording.
private let multiLanguage = """
{
  "id": "ml",
  "title": "Nine languages",
  "duration": 1197,
  "formats": [
    {"format_id": "399", "height": 1080, "width": 1920, "vcodec": "av01.0.08M.08", "acodec": "none", "fps": 60, "tbr": 2000},
    {"format_id": "140-7", "vcodec": "none", "acodec": "mp4a.40.2", "abr": 129, "language": "ar", "format_note": "Arabic, medium"},
    {"format_id": "251-7", "vcodec": "none", "acodec": "opus", "abr": 149, "language": "es", "format_note": "Spanish, medium"},
    {"format_id": "251-8", "vcodec": "none", "acodec": "opus", "abr": 134, "language": "en-US", "format_note": "English (US) original (default), medium"}
  ]
}
"""

@Test func theRecordingWinsOverADub() throws {
    let options = FormatSelector.options(for: try probe(multiLanguage))
    let best = try #require(options.first)
    // 251-7 is louder, yet the site marks 251-8 as the language the video was recorded in.
    #expect(best.formatSelection.hasPrefix("399+251-8"))
    let audio = try #require(options.first { $0.kind == .audio })
    #expect(audio.formatSelection.hasPrefix("bestaudio[format_note*=original]"))
}

// The recording is marked only by `language_preference`, and the dub is louder.
private let preferenceOnly = """
{
  "id": "po",
  "title": "Preference only",
  "language": "en-US",
  "duration": 600,
  "formats": [
    {"format_id": "399", "height": 1080, "width": 1920, "vcodec": "av01.0.08M.08", "acodec": "none", "tbr": 2000},
    {"format_id": "251-1", "vcodec": "none", "acodec": "opus", "abr": 160, "language": "es", "format_note": "Spanish, medium", "language_preference": -1},
    {"format_id": "251-8", "vcodec": "none", "acodec": "opus", "abr": 134, "language": "en-US", "format_note": "English (US), medium", "language_preference": 10}
  ]
}
"""

@Test func theLanguagePreferenceMarksTheRecording() throws {
    let options = FormatSelector.options(for: try probe(preferenceOnly))
    #expect(options.first?.formatSelection.hasPrefix("399+251-8") == true)
}

// No track says "original", but the video reports its own language as en-US.
private let languageOnly = """
{
  "id": "lo",
  "title": "Language only",
  "language": "en-US",
  "duration": 600,
  "formats": [
    {"format_id": "399", "height": 1080, "width": 1920, "vcodec": "av01.0.08M.08", "acodec": "none", "tbr": 2000},
    {"format_id": "251-1", "vcodec": "none", "acodec": "opus", "abr": 160, "language": "es", "format_note": "Spanish, medium"},
    {"format_id": "251-8", "vcodec": "none", "acodec": "opus", "abr": 134, "language": "en-US", "format_note": "English (US), medium"}
  ]
}
"""

@Test func theVideoLanguageMarksTheRecording() throws {
    let options = FormatSelector.options(for: try probe(languageOnly))
    #expect(options.first?.formatSelection.hasPrefix("399+251-8") == true)
}

// A muxed 720p file in a dub, beside the recorded track on its own.
private let muxedDub = """
{
  "id": "md",
  "title": "Muxed dub",
  "language": "en-US",
  "duration": 600,
  "formats": [
    {"format_id": "22-1", "height": 720, "width": 1280, "vcodec": "avc1.64001F", "acodec": "mp4a.40.2", "tbr": 1200, "language": "es", "format_note": "Spanish 720p"},
    {"format_id": "136", "height": 720, "width": 1280, "vcodec": "avc1.4d401f", "acodec": "none", "tbr": 1100},
    {"format_id": "251-1", "vcodec": "none", "acodec": "opus", "abr": 160, "language": "es", "format_note": "Spanish, medium", "language_preference": -1},
    {"format_id": "251-8", "vcodec": "none", "acodec": "opus", "abr": 134, "language": "en-US", "format_note": "English (US) original (default), medium", "language_preference": 10}
  ]
}
"""

@Test func aMuxedDubIsSkipped() throws {
    let options = FormatSelector.options(for: try probe(muxedDub))
    let selection = try #require(options.first?.formatSelection)
    #expect(selection.hasPrefix("136+251-8"))
}

// The description track for blind listeners is the loudest, but it is not the sound of the video.
private let described = """
{
  "id": "de",
  "title": "Described",
  "language": "en-US",
  "duration": 600,
  "formats": [
    {"format_id": "399", "height": 1080, "width": 1920, "vcodec": "av01.0.08M.08", "acodec": "none", "tbr": 2000},
    {"format_id": "251-desc", "vcodec": "none", "acodec": "opus", "abr": 192, "language": "en-US", "format_note": "English (US) descriptive, medium", "language_preference": -10},
    {"format_id": "251-8", "vcodec": "none", "acodec": "opus", "abr": 134, "language": "en-US", "format_note": "English (US) original (default), medium", "language_preference": 10}
  ]
}
"""

@Test func aDescriptionTrackIsNeverTaken() throws {
    let options = FormatSelector.options(for: try probe(described))
    #expect(options.first?.formatSelection.hasPrefix("399+251-8") == true)
}

@Test func everySelectionKeepsAFallback() throws {
    let model = try probe(youtubeLike)
    for option in FormatSelector.options(for: model) where option.kind != .audio {
        #expect(option.formatSelection.contains("/bv*[height<="))
    }
}

@Test func progressLineIsParsed() {
    var parser = ProgressParser()
    let line = #"PROG {"status": "downloading", "downloaded_bytes": 2048, "total_bytes": 4096, "speed": 1024.5, "eta": 2}"#
    let events = parser.consume(line: line)
    guard case .progress(let progress)? = events.first else {
        Issue.record("Expected a progress event")
        return
    }
    #expect(progress.bytesDownloaded == 2048)
    #expect(progress.bytesTotal == 4096)
    #expect(progress.speedBps > 1024)
    #expect(progress.etaSeconds == 2)
}

@Test func mergeLineBecomesAPhase() {
    var parser = ProgressParser()
    let events = parser.consume(line: "[Merger] Merging formats into \"/tmp/out.mp4\"")
    #expect(events.contains { if case .phase(.merge) = $0 { return true } else { return false } })
}

@Test func errorsMapToTheRightCode() {
    #expect(ErrorMapper.code(forLog: "ERROR: This video is DRM protected") == .drmProtected)
    #expect(ErrorMapper.code(forLog: "ERROR: Unsupported URL: https://example.com") == .unsupportedURL)
    #expect(ErrorMapper.code(forLog: "Unable to download webpage: timed out") == .network)
    #expect(ErrorMapper.code(forLog: "HTTP Error 429: Too Many Requests") == .rateLimited)
}

@Test func templateExpansionUsesProbeValues() throws {
    let model = try probe(youtubeLike)
    let name = FilenameTemplate.expand("%(title)s [%(id)s].%(ext)s",
                                      title: model.displayTitle,
                                      id: model.id,
                                      ext: "mp4")
    #expect(name == "A test video [abc123].mp4")
}

@Test func templateClampsLongNames() {
    let long = String(repeating: "ä", count: 400)
    #expect(FilenameTemplate.sanitize(long).utf8.count <= 240)
}

@Test func playlistNumbersArePadded() {
    #expect(FilenameTemplate.playlistWidth(largestNumber: 9) == 2)
    #expect(FilenameTemplate.playlistWidth(largestNumber: 40) == 2)
    #expect(FilenameTemplate.playlistWidth(largestNumber: 120) == 3)
    #expect(FilenameTemplate.playlistPrefix(index: 3, width: 2) == "03 - ")
    #expect(FilenameTemplate.playlistPrefix(index: 12, width: 3) == "012 - ")
    #expect(FilenameTemplate.playlistWidth(range: "1-4") == 2)
    #expect(FilenameTemplate.playlistWidth(range: "95-120") == 3)
    #expect(FilenameTemplate.playlistIndexToken(range: "95-120") == "%(playlist_index)03d - ")
}

@Test func aPlaylistEntryKeepsItsPlaceInTheFileName() throws {
    let item = playlistItem(index: 7, width: 2, playlistItems: "")
    let plan = DownloadPlan(item: item, selection: "bv*+ba/b",
                            tempDirectory: URL(fileURLWithPath: "/tmp/vidsink"),
                            binaries: Binaries(ytDlp: URL(fileURLWithPath: "/usr/bin/env")))
    #expect(plan.filenameTemplate == "07 - %(title)s.%(ext)s")
    #expect(YtDlpCommandBuilder.outputTemplate(plan).hasSuffix("/07 - %(title)s.%(ext)s"))
}

@Test func aPlaylistRunNumbersItsFilesItself() throws {
    let item = playlistItem(index: nil, width: nil, playlistItems: "95-120")
    let plan = DownloadPlan(item: item, selection: "bv*+ba/b",
                            tempDirectory: URL(fileURLWithPath: "/tmp/vidsink"),
                            binaries: Binaries(ytDlp: URL(fileURLWithPath: "/usr/bin/env")))
    #expect(YtDlpCommandBuilder.outputTemplate(plan)
        .hasSuffix("%(playlist_title)s/%(playlist_index)03d - %(title)s.%(ext)s"))
}

@Test func thePlaylistNumberSwitchTurnsTheNumberOff() throws {
    let binaries = Binaries(ytDlp: URL(fileURLWithPath: "/usr/bin/env"))
    let temp = URL(fileURLWithPath: "/tmp/vidsink")

    let entry = DownloadPlan(item: playlistItem(index: 7, width: 2, playlistItems: ""),
                             selection: "bv*+ba/b", tempDirectory: temp, binaries: binaries,
                             numberPlaylistFiles: false)
    #expect(entry.filenameTemplate == "%(title)s.%(ext)s")
    #expect(!YtDlpCommandBuilder.outputTemplate(entry).contains("07 - "))

    let run = DownloadPlan(item: playlistItem(index: nil, width: nil, playlistItems: "1-4"),
                           selection: "bv*+ba/b", tempDirectory: temp, binaries: binaries,
                           numberPlaylistFiles: false)
    #expect(YtDlpCommandBuilder.outputTemplate(run) == "/tmp/vidsink/%(playlist_title)s/%(title)s.%(ext)s")
}

private func playlistItem(index: Int?, width: Int?, playlistItems: String) -> DownloadItem {
    var item = DownloadItem(url: "https://x.test/w", canonicalURL: "https://x.test/w", title: "A test video")
    item.playlistTitle = "List"
    item.playlistIndex = index
    item.playlistNumberWidth = width
    item.preset.playlistItems = playlistItems
    return item
}
