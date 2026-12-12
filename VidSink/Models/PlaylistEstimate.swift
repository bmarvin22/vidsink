import Foundation

/// A rough size for a playlist before it is queued: duration times a bitrate for the chosen cap.
/// A playlist probe carries no per-video formats, so this is an estimate, never a promise.
enum PlaylistEstimate {

    /// Bits per second for the chosen cap, video and audio together.
    static func bitsPerSecond(height: Int?, audioOnly: Bool, audioKbps: Int) -> Double {
        if audioOnly {
            return Double(max(audioKbps, 32)) * 1_000
        }
        let video: Double
        switch height {
        case .some(2160): video = 14_000_000
        case .some(1440): video = 9_000_000
        case .some(1080): video = 4_500_000
        case .some(720): video = 2_500_000
        case .some(480): video = 1_200_000
        case .some(360): video = 700_000
        default: video = 8_000_000
        }
        return video + 128_000
    }

    /// Total bytes for a list of durations. An entry with no duration takes the average of the rest.
    static func bytes(durations: [Double?], height: Int?, audioOnly: Bool, audioKbps: Int) -> Int64 {
        let known = durations.compactMap { $0 }.filter { $0 > 0 }
        guard !known.isEmpty else { return 0 }
        let average = known.reduce(0, +) / Double(known.count)
        let seconds = durations.reduce(0.0) { total, value in
            let duration = (value ?? 0) > 0 ? (value ?? 0) : average
            return total + duration
        }
        return Int64(seconds * bitsPerSecond(height: height, audioOnly: audioOnly, audioKbps: audioKbps) / 8)
    }

    /// "1.4 GB", or an empty string when there is nothing to say.
    static func text(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "" }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB]
        formatter.countStyle = .file
        formatter.includesUnit = true
        return formatter.string(fromByteCount: bytes)
    }
}
