import AppKit
import SwiftUI

/// A small window that sits above other apps and takes a link at any time.
/// It floats on every Space, has no title bar, and is moved by dragging its body.
@MainActor
final class DropPanelController {
    static let shared = DropPanelController()
    static let size = NSSize(width: 208, height: 56)

    private var panel: NSPanel?
    private let autosaveName = "VidSinkDropPanel"

    var isVisible: Bool { panel?.isVisible == true }

    func show(model: AppModel) {
        if let panel {
            panel.orderFrontRegardless()
            return
        }
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: DropPanelView().environment(model))

        if !panel.setFrameUsingName(autosaveName) {
            panel.setFrameOrigin(defaultOrigin())
        }
        panel.setFrameAutosaveName(autosaveName)

        self.panel = panel
        panel.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
    }

    /// Top right, under the menu bar, clear of the Dock.
    private func defaultOrigin() -> NSPoint {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSPoint(x: screen.maxX - Self.size.width - 24,
                       y: screen.maxY - Self.size.height - 16)
    }
}

// MARK: - The panel's content

/// One line, one target: a dropped link goes to the queue the moment it lands.
struct DropPanelView: View {
    @Environment(AppModel.self) private var model
    @State private var isTargeted = false

    private var title: String {
        if isTargeted { return "Drop it" }
        return model.activeCount > 0 ? "\(model.activeCount) running" : "Drop a link"
    }

    private var detail: String {
        if isTargeted { return "Add to the queue" }
        if model.activeCount > 0 { return "\(Int(model.aggregateProgress * 100))% done" }
        return "VidSink is ready"
    }

    var body: some View {
        HStack(spacing: Metric.gap12) {
            VidSinkMark(size: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(TypeScale.bodyMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text(detail)
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Button {
                model.setDropPanelVisible(false)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.textMuted)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Hide the drop panel")
        }
        .padding(.horizontal, Metric.gap16)
        .frame(width: DropPanelController.size.width, height: DropPanelController.size.height)
        .glassSurface(cornerRadius: Radius.card)
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(isTargeted ? Theme.accent : Theme.hairlineStrong, lineWidth: 1)
        )
        .scaleEffect(isTargeted ? 1.03 : 1)
        .animation(Motion.feedback, value: isTargeted)
        .onDrop(of: [.url, .fileURL, .plainText], isTargeted: $isTargeted) { providers in
            DropHandler.handle(providers) { text in
                model.handleIncomingText(text)
            }
            return true
        }
        .help("Drop a link here to add it to VidSink")
    }
}
