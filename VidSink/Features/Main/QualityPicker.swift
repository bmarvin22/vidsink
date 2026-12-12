import SwiftUI

/// Quality pills and the per-download options. The pills come from the probe, so nothing is faked.
struct QualityPicker: View {
    @Environment(AppModel.self) private var model

    private let columns = [GridItem(.adaptive(minimum: 78, maximum: 130), spacing: Metric.gap8, alignment: .leading)]

    var body: some View {
        VStack(alignment: .leading, spacing: Metric.gap12) {
            SectionLabel(text: "Quality")
            LazyVGrid(columns: columns, alignment: .leading, spacing: Metric.gap8) {
                ForEach(model.qualityOptions) { option in
                    QualityPill(option: option, isSelected: option.id == model.selectedQualityID) {
                        model.selectedQualityID = option.id
                    }
                }
            }
            if model.selectedQuality?.kind == .audio {
                audioRow
            }
            DownloadOptionsRow()
                .padding(.top, Metric.gap4)
        }
    }

    private var audioRow: some View {
        HStack(spacing: Metric.gap8) {
            ForEach(AudioFormat.allCases) { format in
                AudioChip(title: format.title, isSelected: model.preset.audioFormat == format) {
                    model.preset.audioFormat = format
                    model.refreshQualityOptions()
                }
            }
            Rectangle()
                .fill(Theme.hairline)
                .frame(width: 1, height: 12)
                .padding(.horizontal, 2)
            ForEach([128, 192, 256, 320], id: \.self) { rate in
                AudioChip(title: "\(rate)", isSelected: model.preset.audioBitrate == rate, suffix: "kbps") {
                    model.preset.audioBitrate = rate
                    model.refreshQualityOptions()
                }
            }
        }
    }
}

private struct AudioChip: View {
    var title: String
    var isSelected: Bool
    var suffix: String?
    var action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Text(title)
                    .font(TypeScale.monoMedium)
                if let suffix {
                    Text(suffix)
                        .font(TypeScale.meta)
                        .foregroundStyle(Theme.textMuted)
                }
            }
            .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(isSelected ? Theme.raised : (isHovering ? Theme.raised.opacity(0.6) : Color.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(isSelected ? Theme.accent.opacity(0.7) : Theme.hairline, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(Motion.feedback, value: isHovering)
        .animation(Motion.feedback, value: isSelected)
    }
}
