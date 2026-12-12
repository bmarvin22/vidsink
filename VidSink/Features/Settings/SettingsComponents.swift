import SwiftUI
import AppKit

// MARK: - Settings building blocks
//
// Quiet chrome: a group label, one card, rows aligned to the trailing edge.
// Every control writes the SettingsStore immediately; there is no Apply button.

struct SettingsGroup<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Metric.gap8) {
            SectionLabel(text: title)
            PanelCard(padding: Metric.gap16) {
                VStack(alignment: .leading, spacing: Metric.gap4) {
                    content
                }
            }
        }
    }
}

struct SettingsRow<Control: View>: View {
    var label: String
    var detail: String? = nil
    @ViewBuilder var control: Control

    var body: some View {
        HStack(alignment: .center, spacing: Metric.gap16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(TypeScale.body)
                    .foregroundStyle(Theme.textPrimary)
                if let detail {
                    Text(detail)
                        .font(TypeScale.meta)
                        .foregroundStyle(Theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: Metric.gap12)
            control
        }
        .frame(minHeight: 32)
        .padding(.vertical, 4)
    }
}

struct SettingsToggleRow: View {
    var label: String
    var detail: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        SettingsRow(label: label, detail: detail) {
            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .tint(Theme.accent)
                .labelsHidden()
                .controlSize(.small)
        }
    }
}

/// Text field that sits in the ramp instead of using the default bezel.
struct SettingsField: View {
    var placeholder: String
    @Binding var text: String
    var mono: Bool = false
    var width: CGFloat = 240

    @FocusState private var isFocused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(mono ? TypeScale.mono : TypeScale.body)
            .foregroundStyle(Theme.textPrimary)
            .focused($isFocused)
            .padding(.horizontal, Metric.gap8)
            .frame(width: width, height: 28)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(Theme.raised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(isFocused ? Theme.accent.opacity(0.7) : Theme.hairline, lineWidth: 1)
            )
            .animation(Motion.feedback, value: isFocused)
    }
}

/// A quiet numeric field for values that are not stepped.
struct SettingsNumberField: View {
    var placeholder: String
    @Binding var value: Int
    var width: CGFloat = 96

    var body: some View {
        TextField(placeholder, value: $value, format: .number)
            .textFieldStyle(.plain)
            .font(TypeScale.mono)
            .foregroundStyle(Theme.textPrimary)
            .multilineTextAlignment(.trailing)
            .padding(.horizontal, Metric.gap8)
            .frame(width: width, height: 28)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(Theme.raised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            )
    }
}

struct SettingsStepper: View {
    @Binding var value: Int
    var range: ClosedRange<Int>
    var suffix: String = ""

    var body: some View {
        HStack(spacing: Metric.gap8) {
            Text(suffix.isEmpty ? "\(value)" : "\(value)\(suffix)")
                .font(TypeScale.mono)
                .foregroundStyle(Theme.textSecondary)
                .monospacedDigit()
                .frame(minWidth: 44, alignment: .trailing)
            Stepper("", value: $value, in: range)
                .labelsHidden()
                .controlSize(.small)
        }
    }
}

/// Path row: mono path on the left of a Choose button. Middle truncation keeps the filename readable.
struct SettingsPathRow: View {
    var label: String
    var path: String
    var buttonTitle: String = "Choose"
    var detail: String? = nil
    var action: () -> Void

    var body: some View {
        SettingsRow(label: label, detail: detail) {
            HStack(spacing: Metric.gap8) {
                Text(display)
                    .font(TypeScale.mono)
                    .foregroundStyle(path.isEmpty ? Theme.textMuted : Theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 300, alignment: .trailing)
                SettingsButton(title: buttonTitle, action: action)
            }
        }
    }

    private var display: String {
        guard !path.isEmpty else { return "Not set" }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.hasPrefix(home) ? "~" + String(path.dropFirst(home.count)) : path
    }
}

/// Secondary action with a quiet title. Thin wrapper so rows read the same everywhere.
struct SettingsButton: View {
    var title: String
    var symbol: String? = nil
    var isEnabled: Bool = true
    var action: () -> Void

    var body: some View {
        SecondaryButton(title: title, symbol: symbol, isEnabled: isEnabled, action: action)
    }
}

struct SettingsNote: View {
    var text: String

    var body: some View {
        Text(text)
            .font(TypeScale.meta)
            .foregroundStyle(Theme.textMuted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, Metric.gap2)
    }
}

struct SettingsPageHeader: View {
    var title: String
    var subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: Metric.gap4) {
            Text(title)
                .font(TypeScale.screenTitle)
                .foregroundStyle(Theme.textPrimary)
            Text(subtitle)
                .font(TypeScale.body)
                .foregroundStyle(Theme.textSecondary)
        }
    }
}

/// Small menu that offers a fixed set of choices without the pill chrome.
struct SettingsPicker<Value: Hashable, Content: View>: View {
    @Binding var selection: Value
    var width: CGFloat = 220
    @ViewBuilder var content: Content

    var body: some View {
        Picker("", selection: $selection) {
            content
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .frame(width: width, alignment: .trailing)
    }
}
