# VidSink — build notes for the current session

`SPEC.md` is the product spec. This file is the contract between the parts of the app,
and the design rules the UI follows. Read `VidSink/Models/*`, `VidSink/Store/AppModel*.swift`,
`VidSink/Design/*` before writing a view.

Build: `xcodegen generate && xcodebuild -project VidSink.xcodeproj -scheme VidSink -configuration Debug build`

## Direction (unslop pass)

VidSink moves a video from a page into a folder on a Mac.
Character: **exact, quiet, already working**. World: **files on a desk at night** — graphite
surfaces, hairlines, one desk lamp.

- One accent: daylight blue (`Theme.accent`). It marks the primary action, the selected
  quality, the live dot and the progress fill. Nowhere else.
- The only saturated color on a screen is the **real video thumbnail**. Never a gradient
  placeholder, never a gradient anywhere.
- Signature: the **byte ruler** (`ByteRuler`) — a 4 px track with quarter ticks and mono
  byte figures. Only on queue rows and the inspector.
- Type: system SF Pro. Sizes from `TypeScale`. Weights 400 / 500, 600 for the wordmark only.
  Mono (SF Mono) for sizes, durations, percentages, counts.
- Numbers: tabular, one format. Sizes use `ByteCountFormatter` (`Int64.byteSizeLabel`),
  durations use `Double.durationClock`.
- Sentence case everywhere. No uppercase tracked labels. No exclamation marks. No trailing
  periods on labels, buttons, titles or chips. No emoji. No hype words.
- Spacing on the 4 px scale via `Metric`. Nothing off the grid except optical nudges of 1–2 px.
- Radius: `Radius.control` 8, `Radius.card` 12, `Radius.panel` 16. Nested radius = outer − padding.
- Motion: `Motion.feedback` for hover/press, `Motion.popover` for menus, `Motion.enter` for
  entrances. No looping animation, no pulse, no glow, no scale on hover. Never animate layout.
- Icons: SF Symbols, `.font(.system(size: 12.5, weight: .medium))` in `IconButton`, 13 in
  sidebar rows, 16 max elsewhere. One size per context. Never colored except the accent on
  the selected sidebar row and the signature status dot.
- Empty states use `EmptyStateView`. Errors are one quiet sentence plus the mapped action.
- The chrome stays quiet. The thumbnail and the byte ruler carry the craft.

## View contract

`AppModel` is `@MainActor @Observable`. Views read it with
`@Environment(AppModel.self) private var model` and bind with
`@Bindable var model = model`. It is injected once in `RootView` and the app scenes.

Required views and their exact names (RootView and VidSinkApp already reference them):

| View | Owner |
|---|---|
| `MainView`, `URLDropField`, `PreviewCard`, `QualityPicker`, `InspectorView`, `OnboardingView`, `DuplicateSheet`, `ConfirmDestinationSheet` | Main UI |
| `QueueView`, `QueueRow`, `LibraryView`, `MediaCard`, `HistoryView` | Queue + Library UI |
| `SettingsRootView` (+ tab views) | Settings UI |
| `ExtractionBrowserView`, `MenuBarPopover` | System UI |

Sheets take the model from the environment. Each screen draws its own header row; there is
no shared toolbar. Page padding 24, section gap 24, card padding 16–20.

## AppModel surface

State: `section`, `libraryTab`, `showInspector`, `showOnboarding`, `urlText`, `probe`,
`probeState` (`.idle/.probing/.ready/.failed(String)`), `qualityOptions`, `selectedQualityID`,
`preset`, `clipboardSuggestion`, `showSubtitleSheet`, `showPlaylistSheet`, `showAdvancedSheet`,
`showConfirmDestination`, `pendingDestinationItem`, `duplicatePrompt`, `toast`, `recentProbes`,
`items`, `library`, `history`, `libraryFilter`, `librarySort`, `librarySearch`, `libraryLayout`,
`libraryLayout`, `selectedLibraryID`, `historySearch`, `queueSearch`, `isPausedAll`,
`binaries`, `ytDlpVersion`, `ffmpegVersion`, `diskFree`.

Derived: `selectedQuality`, `canDownload`, `estimatedBytes`, `activeItems`, `waitingItems`,
`pausedItems`, `completedItems`, `failedItems`, `activeCount`, `queuedCount`, `totalSpeed`,
`aggregateProgress`, `engineReady`, `destinationLabel`, `diskFreeLabel`, `filteredQueue`,
`filteredLibrary`, `filteredHistory`, `libraryTotalBytes`, `selectedLibraryItem`.

Actions: `handleIncomingText(_:)`, `pasteFromClipboard()`, `acceptClipboardSuggestion()`,
`dismissClipboardSuggestion()`, `scheduleProbe(for:)`, `runProbe(_:)`, `cancelProbe()`,
`clearProbe()`, `requestDownload()`, `enqueue(url:quality:)`, `resolveDuplicate(_:)`
(`.keepBoth/.replace/.skip`), `pause(_:)`, `resume(_:)`, `cancel(_:)`, `retry(_:)`,
`remove(_:)`, `pauseAll()`, `resumeAll()`, `retryFailed()`, `clearCompleted()`,
`setPriority(_:priority:)`, `movePriorityUp(_:)`, `movePriorityDown(_:)`, `reveal(_:)`,
`open(_:)`, `copyPath(_:)`, `copyLog(_:)`, `copyCommandLine(for:)`, `openOutputFolder()`,
`chooseOutputFolder()`, `revealLogFile()`, `refreshEngineInfo()`, `refreshQualityOptions()`,
`showToast(_:kind:actionTitle:)`, `dismissToast()`, `toggleFavorite(_:)`,
`deleteLibraryItem(_:removeFile:)`, `redownload(_:)`, `addHistoryToQueue(_:)`,
`copySourceURL(_:)`, `exportHistoryCSV()`, `importURLs()`, `quickLook(_:)`,
`quickLookNext(offset:proxy:)`, `updateDiskFree()`, `isTextFieldFocused` (set it from the URL field).

## Components

`PrimaryButton(title:symbol:isEnabled:action:)`, `SecondaryButton(title:symbol:isEnabled:action:)`,
`IconButton(symbol:help:tint:action:)`, `PanelCard(padding:content:)`, `Hairline()`,
`SectionLabel(text:trailing:)`, `KeyCap(text:)`, `MetaValue(text:tint:)`, `StatusDot(color:)`,
`ByteRuler(progress:tint:height:showTicks:)`, `QualityPill(option:isSelected:action:)`,
`ThumbnailView(url:aspect:cornerRadius:)`, `EmptyStateView(symbol:title:message:)`,
`ToastView`, `QuietCount(value:)`.

Tokens: `Theme.*` colors, `Metric.*` spacing, `Radius.*`, `TypeScale.*`, `Motion.*`.

## Engine contract (owned by the engine agent)

```swift
actor DownloadEngine: DownloadEngineProtocol {
    init(binaries: Binaries)
    func updateBinaries(_ binaries: Binaries)
    func version() async -> String?
    // protocol:
    func probe(_ request: ProbeRequest) async throws -> MediaProbe      // throws EngineFailure
    func start(_ plan: DownloadPlan) -> AsyncStream<EngineEvent>        // ends with .finished or .failed
    func pause(itemID: UUID); func resume(itemID: UUID)
    func cancel(itemID: UUID); func cancelAll()
}
```

`EngineEvent`: `.started`, `.progress(DownloadProgress)`, `.phase(DownloadPhase)`,
`.note(String)`, `.outputFile(String)`, `.finished`, `.failed(EngineFailure)`.

## Rules

- One screen per file where possible, keep files under ~450 lines.
- Views never spawn `Process`, never touch files except through `AppModel`.
- No new dependencies.
- Every user-visible string in English, sentence case. No hard-coded marketing copy.
- `xcodegen generate` picks up new files automatically; do not edit the `.xcodeproj`.
