import SwiftUI

/// Per-download folder and filename, only when the setting asks for it (F-30).
struct ConfirmDestinationSheet: View {
    @Environment(AppModel.self) private var model
    var item: DownloadItem?

    @State private var filename = ""
    @State private var seed = false
    @State private var askAgain = true

    var body: some View {
        VStack(alignment: .leading, spacing: Metric.gap20) {
            VStack(alignment: .leading, spacing: Metric.gap4) {
                Text("Where to save it")
                    .font(TypeScale.screenTitle)
                    .foregroundStyle(Theme.textPrimary)
                Text(item?.title ?? "This download")
                    .font(TypeScale.body)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
            }

            VStack(alignment: .leading, spacing: Metric.gap8) {
                Text("Folder")
                    .font(TypeScale.sectionLabel)
                    .foregroundStyle(Theme.textMuted)
                HStack(spacing: Metric.gap8) {
                    Text(model.destinationLabel)
                        .font(TypeScale.mono)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: Metric.gap8)
                    SecondaryButton(title: "Choose…", symbol: "folder") {
                        model.chooseOutputFolder()
                    }
                }
            }

            VStack(alignment: .leading, spacing: Metric.gap8) {
                Text("Filename")
                    .font(TypeScale.sectionLabel)
                    .foregroundStyle(Theme.textMuted)
                TextField("", text: $filename)
                    .textFieldStyle(.roundedBorder)
                    .font(TypeScale.body)
                Text("Tokens like %(title)s and %(ext)s still work. A name without an extension gets one.")
                    .font(TypeScale.meta)
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Toggle(isOn: $askAgain) {
                Text("Ask again on the next download")
                    .font(TypeScale.body)
                    .foregroundStyle(Theme.textSecondary)
            }
            .toggleStyle(.checkbox)

            HStack(spacing: Metric.gap8) {
                Spacer(minLength: 0)
                Button("Cancel") {
                    model.pendingDestinationItem = nil
                    model.showConfirmDestination = false
                }
                .buttonStyle(.plain)
                .font(TypeScale.bodyMedium)
                .foregroundStyle(Theme.textSecondary)
                .padding(.trailing, Metric.gap8)
                PrimaryButton(title: "Download", symbol: "arrow.down") {
                    confirm()
                }
            }
        }
        .padding(Metric.gap24)
        .frame(width: 470)
        .background(Theme.page)
        .onAppear {
            guard !seed else { return }
            seed = true
            filename = FilenameTemplate.preview(model.settings.filenameTemplate, for: model.probe)
            askAgain = model.settings.confirmDestination
        }
    }

    private func confirm() {
        guard var pending = item else {
            model.showConfirmDestination = false
            return
        }
        pending.destinationFolder = model.settings.outputFolder
        pending.filenameTemplate = resolvedTemplate(filename)
        model.settings.confirmDestination = askAgain
        model.pendingDestinationItem = nil
        model.showConfirmDestination = false
        model.submit(pending)
    }

    /// A typed name keeps working as a template; a plain name gets the extension token.
    private func resolvedTemplate(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return model.settings.filenameTemplate }
        if trimmed.contains("%(ext)s") { return trimmed }
        let known = ["mp4", "mkv", "webm", "mp3", "m4a", "flac", "opus", "mov", "srt"]
        let ext = (trimmed as NSString).pathExtension.lowercased()
        if known.contains(ext) {
            let base = (trimmed as NSString).deletingPathExtension
            return base + ".%(ext)s"
        }
        return trimmed + ".%(ext)s"
    }
}
