import SwiftUI
import UniformTypeIdentifiers

extension Notification.Name {
    /// Posted by the Download menu's "Focus the link field" command.
    static let vidsinkFocusURLField = Notification.Name("vidsink.focusURLField")
}

/// The one field that matters: paste or drop a link, then get out of the way.
struct URLDropField: View {
    @Environment(AppModel.self) private var model
    @FocusState private var isFocused: Bool
    @State private var isDropTarget = false
    @State private var didFocusOnce = false

    private var isCompact: Bool { !model.urlText.isEmpty }

    private var isFailed: Bool {
        if case .failed = model.probeState { return true }
        return false
    }

    private var urlBinding: Binding<String> {
        Binding(
            get: { model.urlText },
            set: { value in
                model.urlText = value
                model.scheduleProbe(for: value)
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metric.gap8) {
            field
            if let suggestion = model.clipboardSuggestion {
                clipboardRow(suggestion)
            }
        }
        .onChange(of: isFocused) { _, value in
            model.isTextFieldFocused = value
        }
        .onDrop(of: [.url, .fileURL, .plainText], isTargeted: $isDropTarget) { providers in
            DropHandler.handle(providers) { text in
                model.handleIncomingText(text)
            }
            return true
        }
        .onReceive(NotificationCenter.default.publisher(for: .vidsinkFocusURLField)) { _ in
            isFocused = true
        }
        .onAppear {
            guard !didFocusOnce else { return }
            didFocusOnce = true
            if model.urlText.isEmpty { isFocused = true }
        }
    }

    private var field: some View {
        VStack(alignment: .leading, spacing: isCompact ? 0 : Metric.gap8) {
            HStack(spacing: Metric.gap8) {
                Image(systemName: "link")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(isFailed ? Theme.danger : Theme.textMuted)
                    .frame(width: 16)
                TextField("", text: urlBinding, prompt: Text("Paste a video link"))
                    .textFieldStyle(.plain)
                    .font(TypeScale.body)
                    .foregroundStyle(Theme.textPrimary)
                    .focused($isFocused)
                    .onSubmit { model.runProbe(model.urlText) }
                if model.probeState == .probing {
                    ProgressView()
                        .controlSize(.small)
                }
                if !model.urlText.isEmpty {
                    IconButton(symbol: "xmark", help: "Clear the link") {
                        model.clearProbe()
                        isFocused = true
                    }
                }
            }
            if !isCompact {
                Text("Paste a link, or drop it anywhere in this window")
                    .font(TypeScale.meta)
                    .foregroundStyle(Theme.textMuted)
                    .padding(.leading, 24)
            }
        }
        .padding(.horizontal, Metric.gap16)
        .frame(height: isCompact ? 44 : 104, alignment: .center)
        .background(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(isDropTarget ? Theme.accentSoft : Theme.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(
                    isFocused || isDropTarget ? Theme.accent.opacity(0.75) : Theme.hairlineStrong,
                    style: StrokeStyle(lineWidth: 1, dash: isCompact ? [] : [5, 4])
                )
        )
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
        .animation(Motion.feedback, value: isCompact)
    }

    private func clipboardRow(_ suggestion: String) -> some View {
        HStack(spacing: Metric.gap8) {
            Text("On the clipboard")
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textMuted)
            Text(CanonicalURL.host(suggestion) ?? suggestion)
                .font(TypeScale.mono)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            Spacer(minLength: Metric.gap8)
            Button("Use") { model.acceptClipboardSuggestion() }
                .buttonStyle(.plain)
                .font(TypeScale.bodyMedium)
                .foregroundStyle(Theme.accent)
            Button("Dismiss") { model.dismissClipboardSuggestion() }
                .buttonStyle(.plain)
                .font(TypeScale.bodyMedium)
                .foregroundStyle(Theme.textMuted)
        }
        .padding(.horizontal, Metric.gap12)
        .frame(height: 32)
        .background(
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .fill(Theme.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1)
        )
    }
}
