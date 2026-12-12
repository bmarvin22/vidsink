import Foundation

/// Folder names for playlist downloads: safe on disk, readable, and never empty.
enum PlaylistFolder {
    static let fallback = "Playlist"

    static func sanitize(_ raw: String) -> String {
        var name = raw
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: " -")
            .replacingOccurrences(of: "\u{0}", with: "")
        name = name.components(separatedBy: .newlines).joined(separator: " ")
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        while name.contains("  ") {
            name = name.replacingOccurrences(of: "  ", with: " ")
        }
        // A name that starts with a dot or a dash is awkward on disk, and ".." is worse.
        while name.hasPrefix(".") || name.hasPrefix("-") {
            name.removeFirst()
        }
        name = name.trimmingCharacters(in: .whitespaces)
        if name.count > 80 {
            name = String(name.prefix(80)).trimmingCharacters(in: .whitespaces)
        }
        return name.isEmpty ? fallback : name
    }

    /// The same name with " 2", " 3" … when a folder of that name is already there.
    static func unique(_ name: String, in parent: URL) -> String {
        let manager = FileManager.default
        var candidate = name
        var counter = 2
        while manager.fileExists(atPath: parent.appendingPathComponent(candidate).path) {
            candidate = "\(name) \(counter)"
            counter += 1
        }
        return candidate
    }
}
