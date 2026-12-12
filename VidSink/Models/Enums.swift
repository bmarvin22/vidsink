import Foundation
import SwiftUI

// MARK: - Download state machine

enum DownloadState: String, Codable, Sendable, CaseIterable {
    case idle
    case probing
    case ready
    case queued
    case preparing
    case downloading
    case paused
    case postprocessing
    case moving
    case completed
    case failed
    case canceled

    var isTerminal: Bool { self == .completed || self == .failed || self == .canceled }
    var isActive: Bool {
        self == .preparing || self == .downloading || self == .postprocessing || self == .moving
    }
    var isWaiting: Bool { self == .queued }

    /// Quiet, sentence-case status text. No exclamation marks, no trailing periods.
    var title: String {
        switch self {
        case .idle: "Ready"
        case .probing: "Reading link"
        case .ready: "Ready"
        case .queued: "Waiting"
        case .preparing: "Starting"
        case .downloading: "Downloading"
        case .paused: "Paused"
        case .postprocessing: "Converting"
        case .moving: "Saving"
        case .completed: "Done"
        case .failed: "Failed"
        case .canceled: "Canceled"
        }
    }
}

enum DownloadPhase: String, Codable, Sendable {
    case none
    case probe
    case download
    case merge
    case postprocess
    case move
}

// MARK: - Engine errors

enum EngineErrorAction: String, Sendable, Codable {
    case retry
    case login
    case chooseFolder
    case openBrowser
    case openSettings
    case openLog
    case none
}

/// Mirrors SPEC §9. Each code carries a plain-language message and one next action.
enum EngineErrorCode: String, Codable, Sendable, CaseIterable {
    case unsupportedURL
    case drmProtected
    case loginRequired
    case geoBlocked
    case notFound
    case noFormats
    case network
    case rateLimited
    case ageRestricted
    case membersOnly
    case diskFull
    case permissionDenied
    case postprocessFailed
    case engineMissing
    case canceled
    case unknown

    var message: String {
        switch self {
        case .unsupportedURL: "This site is not supported directly"
        case .drmProtected: "This video is protected by DRM and cannot be downloaded"
        case .loginRequired: "This video needs a signed-in session"
        case .geoBlocked: "Blocked in your region. Try a proxy in Settings"
        case .notFound: "The video is unavailable or removed"
        case .noFormats: "No downloadable formats were found"
        case .network: "Network problem. Check the connection"
        case .rateLimited: "The site is rate-limiting. Waiting before the next try"
        case .ageRestricted: "Age-restricted. Sign in to continue"
        case .membersOnly: "This is members-only content"
        case .diskFull: "Not enough disk space"
        case .permissionDenied: "No permission to write there"
        case .postprocessFailed: "Downloaded, but the conversion failed"
        case .engineMissing: "The download engine is missing"
        case .canceled: "Canceled"
        case .unknown: "Something went wrong"
        }
    }

    var action: EngineErrorAction {
        switch self {
        case .unsupportedURL, .noFormats: .openBrowser
        case .loginRequired, .ageRestricted, .membersOnly: .login
        case .network: .retry
        case .rateLimited: .retry
        case .diskFull, .permissionDenied: .chooseFolder
        case .geoBlocked: .openSettings
        case .postprocessFailed, .unknown: .openLog
        case .drmProtected, .notFound, .canceled, .engineMissing: .none
        }
    }
}

// MARK: - Navigation

enum SidebarSection: String, CaseIterable, Identifiable, Sendable {
    case downloads
    case queue
    case library
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .downloads: "Downloads"
        case .queue: "Queue"
        case .library: "Library"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .downloads: "arrow.down.circle"
        case .queue: "list.bullet"
        case .library: "square.grid.2x2"
        case .settings: "gearshape"
        }
    }

    var shortcut: KeyEquivalent {
        switch self {
        case .downloads: "1"
        case .queue: "2"
        case .library: "3"
        case .settings: "4"
        }
    }
}

enum LibraryTab: String, CaseIterable, Identifiable, Sendable {
    case library
    case history
    var id: String { rawValue }
    var title: String { self == .library ? "Library" : "History" }
}

enum LibraryFilter: String, CaseIterable, Identifiable, Sendable {
    case all, video, audio, favorites
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: "All"
        case .video: "Video"
        case .audio: "Audio"
        case .favorites: "Favorites"
        }
    }
}

enum LibrarySort: String, CaseIterable, Identifiable, Sendable {
    case newest, oldest, title, size, duration
    var id: String { rawValue }
    var title: String {
        switch self {
        case .newest: "Newest"
        case .oldest: "Oldest"
        case .title: "Title"
        case .size: "Size"
        case .duration: "Duration"
        }
    }
}

// MARK: - Settings enums

enum DuplicatePolicy: String, Codable, Sendable, CaseIterable, Identifiable {
    case ask, skip, replace, number
    var id: String { rawValue }
    var title: String {
        switch self {
        case .ask: "Ask"
        case .skip: "Skip"
        case .replace: "Replace"
        case .number: "Keep both"
        }
    }
}

enum PostAction: String, Codable, Sendable, CaseIterable, Identifiable {
    case off
    case remuxMP4
    case convertMP4
    case audioOnly
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: "Leave the file as downloaded"
        case .remuxMP4: "Remux to MP4"
        case .convertMP4: "Convert to MP4"
        case .audioOnly: "Audio only"
        }
    }
}

enum CookieSource: String, Codable, Sendable, CaseIterable, Identifiable {
    case off, safari, chrome, firefox, brave, edge, file
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: "None"
        case .safari: "Safari"
        case .chrome: "Chrome"
        case .firefox: "Firefox"
        case .brave: "Brave"
        case .edge: "Edge"
        case .file: "Cookie file"
        }
    }
    var isBrowser: Bool { self != .off && self != .file }
}

enum AppearanceMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: "Follow the system"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum AudioFormat: String, Codable, Sendable, CaseIterable, Identifiable {
    case mp3, m4a, flac, opus
    var id: String { rawValue }
    var title: String { rawValue.uppercased() }
}

enum VideoContainer: String, Codable, Sendable, CaseIterable, Identifiable {
    case mp4, mkv, webm
    var id: String { rawValue }
    var title: String { rawValue.uppercased() }
}

enum CodecPreference: String, Codable, Sendable, CaseIterable, Identifiable {
    case any, h264, h265, av1, vp9
    case macos
    var id: String { rawValue }
    var title: String {
        switch self {
        case .any: "Any codec"
        case .h264: "H.264"
        case .h265: "HEVC"
        case .av1: "AV1"
        case .vp9: "VP9"
        case .macos: "macOS friendly"
        }
    }
    var ytdlpPrefix: String? {
        switch self {
        case .any, .macos: nil
        case .h264: "h264"
        case .h265: "hevc"
        case .av1: "av1"
        case .vp9: "vp9"
        }
    }
}

enum SubtitleMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case embed, sidecar
    var id: String { rawValue }
    var title: String { self == .embed ? "Embed in the video" : "Write a separate file" }
}

enum SubtitleFormat: String, Codable, Sendable, CaseIterable, Identifiable {
    case srt, vtt, ass
    var id: String { rawValue }
    var title: String { rawValue.uppercased() }
}
