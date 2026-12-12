import SwiftUI
import AppKit

// MARK: - History table

struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var isConfirmingClear = false

    var body: some View {
        VStack(spacing: 0) {
            toolbar

            if model.filteredHistory.isEmpty {
                EmptyStateView(
                    symbol: "clock",
                    title: "No downloads yet",
                    message: "Every attempt lands here, finished or not"
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                        Section {
                            ForEach(model.filteredHistory) { record in
                                HistoryRow(record: record)
                                Hairline()
                            }
                        } header: {
                            headerRow
                                .background(Theme.page)
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: Metric.gap8) {
            Text("Every attempt, newest first")
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textMuted)
            Spacer(minLength: Metric.gap16)
            SecondaryButton(title: "Export CSV", symbol: "square.and.arrow.up") {
                model.exportHistoryCSV()
            }
            IconButton(symbol: "trash", help: "Clear history") {
                isConfirmingClear = true
            }
            .disabled(model.history.isEmpty)
        }
        .padding(.horizontal, Metric.pagePadding)
        .padding(.bottom, Metric.gap12)
        .confirmationDialog("Clear the download history?",
                            isPresented: $isConfirmingClear,
                            titleVisibility: .visible) {
            Button("Clear history", role: .destructive) { model.clearHistory() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The files stay on disk. This only removes the record of each attempt.")
        }
    }

    private var headerRow: some View {
        HStack(spacing: Metric.gap12) {
            Text("Title")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Source")
                .frame(width: 128, alignment: .leading)
            Text("Quality")
                .frame(width: 72, alignment: .leading)
            Text("Size")
                .frame(width: 76, alignment: .trailing)
            Text("Status")
                .frame(width: 80, alignment: .leading)
            Text("Date")
                .frame(width: 104, alignment: .trailing)
            Color.clear.frame(width: 28)
        }
        .font(TypeScale.meta)
        .foregroundStyle(Theme.textMuted)
        .padding(.horizontal, Metric.pagePadding)
        .padding(.vertical, Metric.gap8)
        .overlay(alignment: .bottom) { Hairline() }
    }
}

// MARK: - Row

private struct HistoryRow: View {
    @Environment(AppModel.self) private var model
    var record: HistoryRecord

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: Metric.gap12) {
            HStack(spacing: Metric.gap8) {
                ThumbnailView(url: record.thumbnailURL.flatMap(URL.init(string:)), cornerRadius: 3)
                    .frame(width: 40, height: 23)
                StatusDot(color: statusColor)
                Text(record.title)
                    .font(TypeScale.body)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(record.extractor ?? "link")
                .frame(width: 128, alignment: .leading)
                .lineLimit(1)

            Text(record.qualityLabel)
                .frame(width: 72, alignment: .leading)

            Text(record.bytes?.byteSizeLabel ?? "—")
                .frame(width: 76, alignment: .trailing)
                .monospacedDigit()

            Text(statusTitle)
                .foregroundStyle(statusTint)
                .frame(width: 80, alignment: .leading)

            Text(record.finishedAt.compactRelative)
                .frame(width: 104, alignment: .trailing)

            Menu {
                rowMenu
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .font(TypeScale.mono)
        .foregroundStyle(Theme.textMuted)
        .padding(.horizontal, Metric.pagePadding)
        .frame(height: 40)
        .background(isHovering ? Theme.raised.opacity(0.25) : Color.clear)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .animation(Motion.feedback, value: isHovering)
        .onTapGesture(count: 2) { model.reveal(record.destinationPath) }
        .contextMenu { rowMenu }
        .help(record.errorMessage ?? record.title)
    }

    @ViewBuilder
    private var rowMenu: some View {
        if record.destinationPath != nil {
            Button("Show in Finder") { model.reveal(record.destinationPath) }
        }
        Button("Copy source link") { model.copySourceURL(record.url) }
        Button("Download again") { model.addHistoryToQueue(record) }
        if let message = record.errorMessage {
            Button("Copy error") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(message, forType: .string)
                model.showToast("Error copied")
            }
        }
    }

    private var statusTitle: String {
        switch record.status {
        case .completed: "Done"
        case .failed: "Failed"
        case .canceled: "Canceled"
        default: record.status.title
        }
    }

    private var statusTint: Color {
        switch record.status {
        case .completed: Theme.success
        case .failed: Theme.danger
        default: Theme.textMuted
        }
    }

    private var statusColor: Color {
        statusTint.opacity(record.status == .completed || record.status == .failed ? 1 : 0.5)
    }
}
