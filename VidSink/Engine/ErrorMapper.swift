import Foundation

/// Maps engine output to the error taxonomy in SPEC §9.
enum ErrorMapper {
    static func code(forLog log: String, exitCode: Int32 = 1) -> EngineErrorCode {
        let text = log.lowercased()

        func contains(_ needles: String...) -> Bool {
            needles.contains { text.contains($0.lowercased()) }
        }

        if contains("drm", "protected by drm") { return .drmProtected }
        if contains("unsupported url", "no suitable extractor", "is not a valid url") { return .unsupportedURL }
        if contains("private video", "login required", "sign in to confirm", "requested content is not available, sign")
            { return .loginRequired }
        if contains("members-only", "members only", "join this channel") { return .membersOnly }
        if contains("confirm your age", "age-restricted", "age restricted") { return .ageRestricted }
        if contains("not available in your country", "not available from your location", "geo restrict") { return .geoBlocked }
        if contains("video unavailable", "does not exist", "404", "removed by the uploader", "no video formats found")
            { return .notFound }
        if contains("no space left", "enospc", "not enough disk") { return .diskFull }
        if contains("permission denied", "eacces", "operation not permitted") { return .permissionDenied }
        if contains("429", "too many requests") { return .rateLimited }
        if contains("unable to download", "timed out", "connection reset", "nodename nor servname", "ssl", "network is unreachable")
            { return .network }
        if contains("ffmpeg exited", "conversion failed", "postprocessing") { return .postprocessFailed }
        if contains("no such file", "engine missing") { return .engineMissing }
        if exitCode == 130 || contains("interrupted by user") { return .canceled }
        return .unknown
    }

    /// The most useful line of a failed run: the last non-empty one, trimmed.
    static func meaningfulLine(inLog log: String) -> String? {
        let lines = log
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.last.map { String($0.prefix(300)) }
    }

    static func failure(log: String, exitCode: Int32, fallback: String? = nil) -> EngineFailure {
        let code = code(forLog: log, exitCode: exitCode)
        let detail = meaningfulLine(inLog: log) ?? fallback
        return EngineFailure(code: code, message: code.message, detail: detail)
    }
}
