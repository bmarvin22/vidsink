import SwiftUI

/// Shown when the link is already on this Mac and the policy is Ask.
struct DuplicateSheet: View {
    @Environment(AppModel.self) private var model
    var prompt: DuplicatePrompt

    private var existingName: String {
        URL(fileURLWithPath: prompt.existingPath).lastPathComponent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metric.gap20) {
            VStack(alignment: .leading, spacing: Metric.gap4) {
                Text("Already in your library")
                    .font(TypeScale.screenTitle)
                    .foregroundStyle(Theme.textPrimary)
                Text(prompt.item.title)
                    .font(TypeScale.body)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
            }

            PanelCard(padding: Metric.gap12) {
                HStack(spacing: Metric.gap8) {
                    Image(systemName: "doc")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(Theme.textMuted)
                    Text(existingName)
                        .font(TypeScale.mono)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                }
            }

            Text("Keep both writes a second file with a number. Replace overwrites the old one.")
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: Metric.gap8) {
                Button("Skip") {
                    model.resolveDuplicate(.skip)
                }
                .buttonStyle(.plain)
                .font(TypeScale.bodyMedium)
                .foregroundStyle(Theme.textSecondary)

                Spacer(minLength: Metric.gap16)

                SecondaryButton(title: "Replace") {
                    model.resolveDuplicate(.replace)
                }
                PrimaryButton(title: "Keep both") {
                    model.resolveDuplicate(.keepBoth)
                }
            }
        }
        .padding(Metric.gap24)
        .frame(width: 460)
        .background(Theme.page)
    }
}
