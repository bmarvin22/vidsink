import SwiftUI
import AppKit

// MARK: - Buttons

struct PrimaryButton: View {
    var title: String
    var symbol: String?
    var isEnabled: Bool = true
    var action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Metric.gap8) {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
                }
                Text(title).font(TypeScale.bodyMedium)
            }
            .foregroundStyle(Theme.primaryText.opacity(isEnabled ? 1 : 0.5))
            .padding(.horizontal, Metric.gap16)
            .frame(height: 34)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(Theme.primaryFill.opacity(isEnabled ? (isHovering ? 0.88 : 1) : 0.35))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onHover { isHovering = $0 }
        .animation(Motion.feedback, value: isHovering)
    }
}

struct SecondaryButton: View {
    var title: String
    var symbol: String?
    var isEnabled: Bool = true
    var action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Metric.gap8) {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 12, weight: .medium))
                }
                Text(title).font(TypeScale.bodyMedium)
            }
            .foregroundStyle(Theme.textPrimary.opacity(isEnabled ? 1 : 0.4))
            .padding(.horizontal, Metric.gap12)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(isHovering ? Theme.raised : Theme.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(Theme.hairlineStrong, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onHover { isHovering = $0 }
        .animation(Motion.feedback, value: isHovering)
    }
}

/// Icon-only control that stays inside the palette.
struct IconButton: View {
    var symbol: String
    var help: String
    var tint: Color = Theme.textSecondary
    var action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(isHovering ? Theme.textPrimary : tint)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        .fill(isHovering ? Theme.raised : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { isHovering = $0 }
        .animation(Motion.feedback, value: isHovering)
    }
}

// MARK: - Surfaces

struct PanelCard<Content: View>: View {
    var padding: CGFloat = Metric.gap16
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
                    .fill(Theme.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            )
    }
}

struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(height: 1)
    }
}

/// Sentence-case group label. No uppercase tracking.
struct SectionLabel: View {
    var text: String
    var trailing: String?

    var body: some View {
        HStack {
            Text(text)
                .font(TypeScale.sectionLabel)
                .foregroundStyle(Theme.textMuted)
            Spacer(minLength: 0)
            if let trailing {
                Text(trailing)
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
                    .monospacedDigit()
            }
        }
    }
}

struct KeyCap: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
            .foregroundStyle(Theme.textMuted)
            .padding(.horizontal, 5)
            .frame(height: 17)
            .background(
                RoundedRectangle(cornerRadius: Radius.keycap, style: .continuous)
                    .fill(Theme.raised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.keycap, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            )
    }
}

/// Quiet meta value: mono, tabular, muted. The app's figure voice.
struct MetaValue: View {
    var text: String
    var tint: Color = Theme.textSecondary

    var body: some View {
        Text(text)
            .font(TypeScale.mono)
            .foregroundStyle(tint)
            .monospacedDigit()
    }
}

struct StatusDot: View {
    var color: Color

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 6, height: 6)
    }
}

// MARK: - Progress meter (the signature)

/// A thin track with quarter ticks and a mono readout. Used on queue rows and the inspector.
struct ByteRuler: View {
    var progress: Double
    var tint: Color = Theme.accent
    var height: CGFloat = 4
    var showTicks: Bool = true

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.raised)
                Capsule()
                    .fill(tint)
                    .frame(width: max(0, min(1, progress)) * geo.size.width)
                // Quarter marks, only while the meter is running. They read as a ruler, not as breaks.
                if showTicks, progress < 0.999 {
                    GeometryReader { marks in
                        ForEach(1..<4, id: \.self) { quarter in
                            Rectangle()
                                .fill(Theme.page.opacity(0.8))
                                .frame(width: 1, height: height)
                                .offset(x: marks.size.width * CGFloat(quarter) / 4)
                        }
                    }
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: height)
        .animation(Motion.feedback, value: progress)
    }
}

// MARK: - Liquid glass

/// macOS 26 draws the system's liquid glass behind the content. Older systems keep the flat card.
struct GlassSurface: ViewModifier {
    var cornerRadius: CGFloat
    var fallback: Color

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            content.background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fallback)
            )
        }
    }
}

extension View {
    func glassSurface(cornerRadius: CGFloat, fallback: Color = Theme.card) -> some View {
        modifier(GlassSurface(cornerRadius: cornerRadius, fallback: fallback))
    }
}

// MARK: - Quality pill

struct QualityPill: View {
    var option: QualityOption
    var isSelected: Bool
    var action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Text(option.label)
                    .font(TypeScale.bodyMedium)
                    .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
                if let detail = option.detail {
                    Text(detail)
                        .font(TypeScale.meta)
                        .foregroundStyle(isSelected ? Theme.textSecondary : Theme.textMuted)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, Metric.gap12)
            .frame(minWidth: 62, minHeight: 38)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(isSelected ? Theme.raised : (isHovering ? Theme.raised.opacity(0.6) : Color.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(isSelected ? Theme.accent.opacity(0.75) : Theme.hairline, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(Motion.feedback, value: isHovering)
        .animation(Motion.feedback, value: isSelected)
        .help(option.badges.isEmpty ? option.label : "\(option.label) · \(option.badges.joined(separator: " · "))")
    }
}

// MARK: - Thumbnail

/// The one place real colour enters the screen: the video's own frame.
struct ThumbnailView: View {
    var url: URL?
    var aspect: CGFloat = 16.0 / 9.0
    var cornerRadius: CGFloat = Radius.control

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Rectangle().fill(Theme.sunken)
                if let url {
                    AsyncImage(url: url, transaction: Transaction(animation: Motion.popover)) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        case .failure:
                            placeholder
                        default:
                            placeholder.opacity(0.5)
                        }
                    }
                } else {
                    placeholder
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.22), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
        .aspectRatio(aspect, contentMode: .fit)
    }

    private var placeholder: some View {
        Image(systemName: "film")
            .font(.system(size: 18, weight: .regular))
            .foregroundStyle(Theme.textMuted.opacity(0.7))
    }
}

// MARK: - Misc

struct EmptyStateView: View {
    var symbol: String
    var title: String
    var message: String

    var body: some View {
        VStack(spacing: Metric.gap8) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(Theme.textMuted)
            Text(title)
                .font(TypeScale.bodyMedium)
                .foregroundStyle(Theme.textSecondary)
            Text(message)
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 280)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(Metric.gap32)
    }
}

struct ToastMessage: Identifiable, Equatable {
    enum Kind: Equatable { case info, success, failure }
    var id = UUID()
    var text: String
    var kind: Kind = .info
    var actionTitle: String?
}

struct ToastView: View {
    var toast: ToastMessage
    var onAction: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        HStack(spacing: Metric.gap12) {
            StatusDot(color: toast.kind == .failure ? Theme.danger : toast.kind == .success ? Theme.success : Theme.accent)
            Text(toast.text)
                .font(TypeScale.body)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
            if let actionTitle = toast.actionTitle {
                Button(actionTitle, action: onAction)
                    .buttonStyle(.plain)
                    .font(TypeScale.bodyMedium)
                    .foregroundStyle(Theme.accent)
            }
            IconButton(symbol: "xmark", help: "Dismiss", action: onDismiss)
                .scaleEffect(0.85)
        }
        .padding(.horizontal, Metric.gap16)
        .frame(height: 40)
        .glassSurface(cornerRadius: Radius.card)
        .shadow(color: Theme.shadow.opacity(0.5), radius: 12, y: 6)
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Theme.hairlineStrong, lineWidth: 1)
        )
    }
}

/// Small neutral count. Never a glowing pill.
struct QuietCount: View {
    var value: Int
    var body: some View {
        Text("\(value)")
            .font(TypeScale.mono)
            .foregroundStyle(Theme.textMuted)
            .monospacedDigit()
    }
}
