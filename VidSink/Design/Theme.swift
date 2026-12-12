import SwiftUI
import AppKit

// MARK: - VidSink design tokens
//
// Direction: exact, quiet, already working. The world is files on a desk at night:
// graphite surfaces, hairlines, and light that falls on the one real object on the
// screen — the video thumbnail and the progress meter.

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }

    /// Light value first, dark value second. Follows the system appearance.
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light)
        })
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

enum Theme {
    // Neutral ramp, tinted a shade toward graphite so the app reads as a Mac tool.
    static let page = Color(light: 0xFAFAFA, dark: 0x141415)
    static let sidebar = Color(light: 0xF2F2F3, dark: 0x0F0F10)
    static let card = Color(light: 0xFFFFFF, dark: 0x19191B)
    static let raised = Color(light: 0xF4F4F5, dark: 0x232325)
    static let sunken = Color(light: 0xEFEFF1, dark: 0x111112)
    static let hairline = Color(light: 0x000000, dark: 0xFFFFFF).opacity(0.09)
    static let hairlineStrong = Color(light: 0x000000, dark: 0xFFFFFF).opacity(0.16)

    static let textPrimary = Color(light: 0x171717, dark: 0xEDEDED)
    static let textSecondary = Color(light: 0x525252, dark: 0xA1A1A6)
    static let textMuted = Color(light: 0x737373, dark: 0x85858B)

    /// The one accent: daylight blue. Used for progress, selection and the live dot.
    static let accent = Color(light: 0x2563EB, dark: 0x5B93FF)
    static let accentSoft = Color(light: 0x2563EB, dark: 0x5B93FF).opacity(0.14)

    /// The mark keeps its own two values in both appearances: warm paper and ink.
    static let markPlate = Color(hex: 0xF3EFE6)
    static let markInk = Color(hex: 0x17181B)

    static let success = Color(light: 0x16A34A, dark: 0x4CC38A)
    static let danger = Color(light: 0xDC2626, dark: 0xE5484D)

    /// Primary fill is the ramp's own off-white / near-black, per the token sheet.
    static let primaryFill = Color(light: 0x171717, dark: 0xEDEDED)
    static let primaryText = Color(light: 0xFFFFFF, dark: 0x141415)

    static let shadow = Color.black.opacity(0.35)
}

enum Metric {
    static let gap2: CGFloat = 2
    static let gap4: CGFloat = 4
    static let gap8: CGFloat = 8
    static let gap12: CGFloat = 12
    static let gap16: CGFloat = 16
    static let gap20: CGFloat = 20
    static let gap24: CGFloat = 24
    static let gap32: CGFloat = 32

    static let rowHeight: CGFloat = 36
    static let controlHeight: CGFloat = 30
    static let sidebarWidth: CGFloat = 236
    static let inspectorWidth: CGFloat = 264
    static let pagePadding: CGFloat = 24
}

enum Radius {
    static let keycap: CGFloat = 4
    static let control: CGFloat = 8
    static let card: CGFloat = 12
    static let panel: CGFloat = 16
}

enum TypeScale {
    static let screenTitle = Font.system(size: 20, weight: .medium)
    static let cardTitle = Font.system(size: 13.5, weight: .medium)
    static let body = Font.system(size: 13, weight: .regular)
    static let bodyMedium = Font.system(size: 13, weight: .medium)
    static let meta = Font.system(size: 11.5, weight: .regular)
    static let metaMedium = Font.system(size: 11.5, weight: .medium)
    static let sectionLabel = Font.system(size: 11.5, weight: .medium)
    static let figure = Font.system(size: 26, weight: .medium)
    static let mono = Font.system(size: 11.5, weight: .regular, design: .monospaced)
    static let monoMedium = Font.system(size: 12, weight: .medium, design: .monospaced)
}

/// One easing and three durations for the whole app.
enum Motion {
    static let feedback = Animation.easeOut(duration: 0.16)
    static let popover = Animation.easeOut(duration: 0.2)
    static let enter = Animation.easeOut(duration: 0.34)
}
