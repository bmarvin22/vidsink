import SwiftUI
import AppKit

// MARK: - One item in the library grid

struct MediaCard: View {
    @Environment(AppModel.self) private var model
    var item: LibraryItem

    @State private var isHovering = false
    @State private var confirmTrash = false

    private var isSelected: Bool { model.selectedLibraryID == item.id }

    var body: some View {
        VStack(alignment: .leading, spacing: Metric.gap8) {
            thumbnail

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(TypeScale.cardTitle)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(metaLine)
                    .font(TypeScale.mono)
                    .foregroundStyle(item.existsOnDisk ? Theme.textMuted : Theme.danger.opacity(0.85))
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(isHovering ? Theme.raised.opacity(0.35) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(isSelected ? Theme.accent : Color.clear, lineWidth: 1.5)
        )
        .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .onHover { isHovering = $0 }
        .animation(Motion.feedback, value: isHovering)
        .onTapGesture(count: 2) { model.open(item.path) }
        .onTapGesture { model.selectedLibraryID = item.id }
        .contextMenu { cardMenu }
        .confirmationDialog("Move \(item.title) to the trash?", isPresented: $confirmTrash) {
            Button("Move to trash", role: .destructive) {
                model.deleteLibraryItem(item, removeFile: true)
            }
            Button("Remove from the library only") {
                model.deleteLibraryItem(item, removeFile: false)
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("The file leaves the Downloads folder.")
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.title), \(item.qualityLabel), \(byteLabel)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: Pieces

    private var thumbnail: some View {
        ThumbnailView(url: item.thumbnailURL.flatMap(URL.init(string:)), cornerRadius: 8)
            .overlay(alignment: .bottomTrailing) {
                if let duration = item.duration, duration > 0 {
                    Text(duration.durationClock)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                        .padding(.horizontal, 5)
                        .frame(height: 17)
                        .background(
                            RoundedRectangle(cornerRadius: Radius.keycap, style: .continuous)
                                .fill(.black.opacity(0.62))
                        )
                        .padding(6)
                }
            }
            .overlay(alignment: .topLeading) {
                if item.isAudio {
                    Image(systemName: "waveform")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(5)
                        .background(Circle().fill(.black.opacity(0.55)))
                        .padding(6)
                }
            }
            .overlay(alignment: .topTrailing) {
                if isHovering {
                    Menu {
                        cardMenu
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(.black.opacity(0.55)))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .padding(6)
                    .transition(.opacity)
                }
            }
            .opacity(item.existsOnDisk ? 1 : 0.45)
            .animation(Motion.popover, value: isHovering)
    }

    @ViewBuilder
    private var cardMenu: some View {
        Button("Play") { model.open(item.path) }
        Button("Show in Finder") { model.reveal(item.path) }
        Button("Copy source link") { model.copySourceURL(item.url) }
        Divider()
        Button("Download again") { model.redownload(item) }
        Button(item.isFavorite ? "Remove from favorites" : "Add to favorites") {
            model.toggleFavorite(item)
        }
        Divider()
        Button("Move to the trash") { confirmTrash = true }
    }

    // MARK: Text

    private var byteLabel: String {
        item.bytes?.byteSizeLabel ?? "Unknown size"
    }

    private var metaLine: String {
        guard item.existsOnDisk else { return "File missing · \(item.sourceLabel)" }
        return "\(byteLabel) · \(item.qualityLabel) · \(item.dateAdded.compactRelative)"
    }
}
