import Foundation
import AppIntents

// MARK: - App Intents (F-81)

enum VidSinkQualityIntent: String, AppEnum {
    case best, uhd, fullHD, hd, sd, audio

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Quality")

    static let caseDisplayRepresentations: [VidSinkQualityIntent: DisplayRepresentation] = [
        .best: "Best available",
        .uhd: "2160p",
        .fullHD: "1080p",
        .hd: "720p",
        .sd: "480p",
        .audio: "Audio only"
    ]

    var height: Int? {
        switch self {
        case .uhd: 2160
        case .fullHD: 1080
        case .hd: 720
        case .sd: 480
        case .best, .audio: nil
        }
    }

    var isAudioOnly: Bool { self == .audio }
}

struct DownloadVideoIntent: AppIntent {
    static let title: LocalizedStringResource = "Download with VidSink"
    static let description = IntentDescription("Adds a video link to the VidSink queue.")
    static let openAppWhenRun: Bool = true

    @Parameter(title: "Link", description: "An http or https link to a video page or a media file")
    var link: URL

    @Parameter(title: "Quality")
    var quality: VidSinkQualityIntent?

    @Parameter(title: "Save to folder", description: "An absolute folder path. Leave empty to use the VidSink setting")
    var destination: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Download \(\.$link) as \(\.$quality)")
    }

    func perform() async throws -> some IntentResult {
        let urlString = link.absoluteString
        let chosen = quality ?? .best
        let folder = destination
        await MainActor.run {
            guard let model = AppServices.shared.model else { return }
            if let folder, folder.hasPrefix("/") {
                model.settings.outputFolder = folder
            }
            guard CanonicalURL.isWebURL(urlString) else { return }
            if chosen.isAudioOnly {
                var option = QualityOption(id: "audio", kind: .audio, label: "Audio", detail: nil,
                                           height: nil, estimatedBytes: nil,
                                           formatSelection: "bestaudio/best")
                option.available = true
                model.enqueue(url: urlString, quality: option)
            } else if let height = chosen.height {
                var option = QualityOption(id: "video-\(height)", kind: .video, label: "\(height)p",
                                           detail: nil, height: height, estimatedBytes: nil,
                                           formatSelection: "bv*[height<=\(height)]+ba/b[height<=\(height)]")
                option.available = true
                model.enqueue(url: urlString, quality: option)
            } else {
                model.enqueue(url: urlString)
            }
            model.section = .queue
            model.showToast("Added to the queue", kind: .success)
        }
        return .result()
    }
}

struct PauseAllDownloadsIntent: AppIntent {
    static let title: LocalizedStringResource = "Pause all VidSink downloads"
    static let description = IntentDescription("Pauses every active download in VidSink.")
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            AppServices.shared.model?.pauseAll()
        }
        return .result()
    }
}

struct ResumeAllDownloadsIntent: AppIntent {
    static let title: LocalizedStringResource = "Resume all VidSink downloads"
    static let description = IntentDescription("Resumes every paused download in VidSink.")
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            AppServices.shared.model?.resumeAll()
        }
        return .result()
    }
}

struct VidSinkShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: DownloadVideoIntent(),
            phrases: [
                "Download a video with \(.applicationName)",
                "Add a link to \(.applicationName)"
            ],
            shortTitle: "Download video",
            systemImageName: "arrow.down.circle"
        )
        AppShortcut(
            intent: PauseAllDownloadsIntent(),
            phrases: ["Pause everything in \(.applicationName)"],
            shortTitle: "Pause all downloads",
            systemImageName: "pause.circle"
        )
    }
}
