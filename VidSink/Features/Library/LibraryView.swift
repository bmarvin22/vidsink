import SwiftUI
import AppKit

// MARK: - Library and history

struct LibraryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        VStack(spacing: 0) {
            header
            if model.libraryTab == .library {
                filterRow
            }
            Hairline()

            Group {
                if model.libraryTab == .library {
                    libraryContent
                } else {
                    HistoryView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            Hairline()
            footer
        }
        .background(Theme.page)
    }

    // MARK: Header

    private var header: some View {
        @Bindable var model = model
        return HStack(spacing: Metric.gap16) {
            Text("Library")
                .font(TypeScale.screenTitle)
                .foregroundStyle(Theme.textPrimary)

            Picker("Section", selection: $model.libraryTab) {
                ForEach(LibraryTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 168)

            Spacer(minLength: Metric.gap16)

            VidSinkSearchField(
                placeholder: model.libraryTab == .library ? "Search library" : "Search history",
                text: model.libraryTab == .library ? $model.librarySearch : $model.historySearch,
                maxWidth: 260
            )

            if model.libraryTab == .library {
                sortMenu
                layoutToggle
            }
        }
        .padding(.horizontal, Metric.pagePadding)
        .frame(height: 64)
    }

    private var filterRow: some View {
        @Bindable var model = model
        return HStack(spacing: Metric.gap12) {
            Picker("Filter", selection: $model.libraryFilter) {
                ForEach(LibraryFilter.allCases) { filter in
                    Text(filter.title).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 300)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, Metric.pagePadding)
        .padding(.bottom, Metric.gap12)
    }

    private var sortMenu: some View {
        @Bindable var model = model
        return Menu {
            ForEach(LibrarySort.allCases) { sort in
                Button {
                    model.librarySort = sort
                } label: {
                    if model.librarySort == sort {
                        Label(sort.title, systemImage: "checkmark")
                    } else {
                        Text(sort.title)
                    }
                }
            }
        } label: {
            HStack(spacing: Metric.gap4) {
                Text("Sort: \(model.librarySort.title)")
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textSecondary)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(Theme.textMuted)
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Sort the library")
    }

    private var layoutToggle: some View {
        @Bindable var model = model
        return HStack(spacing: 2) {
            IconButton(
                symbol: "square.grid.2x2",
                help: "Grid",
                tint: model.libraryLayout == .grid ? Theme.accent : Theme.textMuted
            ) {
                model.libraryLayout = .grid
            }
            IconButton(
                symbol: "list.bullet",
                help: "List",
                tint: model.libraryLayout == .list ? Theme.accent : Theme.textMuted
            ) {
                model.libraryLayout = .list
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .fill(Theme.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1)
        )
    }

    // MARK: Content

    @ViewBuilder
    private var libraryContent: some View {
        if model.filteredLibrary.isEmpty {
            EmptyStateView(
                symbol: "rectangle.on.rectangle",
                title: model.library.isEmpty ? "Nothing saved yet" : "No matches",
                message: model.library.isEmpty
                    ? "Finished downloads appear here with their thumbnail and size"
                    : "Try another filter or a shorter search"
            )
        } else if model.libraryLayout == .grid {
            ScrollView {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 208, maximum: 320), spacing: Metric.gap16, alignment: .top)],
                    alignment: .leading,
                    spacing: Metric.gap20
                ) {
                    ForEach(model.filteredLibrary) { item in
                        MediaCard(item: item)
                            .id(item.id)
                    }
                }
                .padding(Metric.pagePadding)
            }
            .scrollIndicators(.never)
            .focusable()
            .onKeyPress(.space) {
                if let item = model.selectedLibraryItem { model.quickLook(item) }
                return .handled
            }
            .onKeyPress(.rightArrow) {
                model.quickLookNext(offset: 1)
                return .handled
            }
            .onKeyPress(.leftArrow) {
                model.quickLookNext(offset: -1)
                return .handled
            }
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(model.filteredLibrary) { item in
                        LibraryListRow(item: item)
                        if item.id != model.filteredLibrary.last?.id {
                            Hairline().padding(.leading, 80)
                        }
                    }
                }
                .padding(.horizontal, Metric.pagePadding)
                .padding(.vertical, Metric.gap12)
            }
            .scrollIndicators(.never)
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: Metric.gap8) {
            if model.libraryTab == .library {
                MetaValue(text: model.filteredLibrary.count == 1 ? "1 item" : "\(model.filteredLibrary.count) items")
                Text("·").font(TypeScale.meta).foregroundStyle(Theme.textMuted)
                MetaValue(text: model.libraryTotalBytes.byteSizeLabel)
            } else {
                MetaValue(text: model.filteredHistory.count == 1 ? "1 attempt" : "\(model.filteredHistory.count) attempts")
                Text("·").font(TypeScale.meta).foregroundStyle(Theme.textMuted)
                MetaValue(text: model.filteredHistory.reduce(Int64(0)) { $0 + ($1.bytes ?? 0) }.byteSizeLabel)
            }
            Spacer(minLength: 0)
            if model.libraryTab == .library, let selected = model.selectedLibraryItem {
                Text(selected.fileURL.lastPathComponent)
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.horizontal, Metric.pagePadding)
        .frame(height: 40)
        .background(Theme.sidebar.opacity(0.35))
    }
}

// MARK: - List layout row

private struct LibraryListRow: View {
    @Environment(AppModel.self) private var model
    var item: LibraryItem

    @State private var isHovering = false
    @State private var renameFolder: String?
    @State private var renameDraft = ""

    var body: some View {
        HStack(spacing: Metric.gap12) {
            ThumbnailView(url: item.thumbnailURL.flatMap(URL.init(string:)), cornerRadius: 4)
                .frame(width: 56, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(TypeScale.bodyMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text("\(item.sourceLabel) · \(item.qualityLabel)")
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(1)
            }

            Spacer(minLength: Metric.gap16)

            MetaValue(text: item.bytes?.byteSizeLabel ?? "—")
                .frame(width: 80, alignment: .trailing)
            MetaValue(text: item.dateAdded.compactRelative)
                .frame(width: 110, alignment: .trailing)

            IconButton(symbol: "play.fill", help: "Open") { model.open(item.path) }
        }
        .padding(.vertical, Metric.gap8)
        .padding(.horizontal, Metric.gap8)
        .frame(height: 48)
        .background(isHovering ? Theme.raised.opacity(0.3) : Color.clear)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .animation(Motion.feedback, value: isHovering)
        .onTapGesture { model.selectedLibraryID = item.id }
        .onTapGesture(count: 2) { model.open(item.path) }
        .contextMenu {
            Button("Play") { model.open(item.path) }
            Button("Show in Finder") { model.reveal(item.path) }
            Button("Copy source link") { model.copySourceURL(item.url) }
            if let folder = model.folderName(for: item.path) {
                Button("Rename folder “\(folder)”…") {
                    renameDraft = folder
                    renameFolder = folder
                }
            }
            Divider()
            Button("Download again") { model.redownload(item) }
            Button(item.isFavorite ? "Remove from favorites" : "Add to favorites") {
                model.toggleFavorite(item)
            }
        }
        .alert("Rename folder", isPresented: Binding(
            get: { renameFolder != nil },
            set: { if !$0 { renameFolder = nil } }
        )) {
            TextField("Folder name", text: $renameDraft)
            Button("Rename") {
                if let old = renameFolder { model.renamePlaylistFolder(from: old, to: renameDraft) }
                renameFolder = nil
            }
            Button("Cancel", role: .cancel) { renameFolder = nil }
        } message: {
            Text("Every file in the folder moves with it, and the library paths follow.")
        }
    }
}
