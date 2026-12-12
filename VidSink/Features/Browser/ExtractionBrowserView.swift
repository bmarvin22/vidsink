import SwiftUI
import AppKit

/// Finds media a page hides behind a player, then sends it to the queue (F-60…F-64).
struct ExtractionBrowserView: View {
    @Environment(AppModel.self) private var model
    @State private var browser = BrowserController()
    @State private var tab: ResultsTab = .media
    @FocusState private var addressFocused: Bool

    private enum ResultsTab: String, CaseIterable, Identifiable {
        case media, images, links
        var id: String { rawValue }
        var title: String {
            switch self {
            case .media: "Media"
            case .images: "Images"
            case .links: "Links"
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Hairline()
            HStack(spacing: 0) {
                WebViewContainer(controller: browser)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Rectangle()
                    .fill(Theme.hairline)
                    .frame(width: 1)
                resultsRail
                    .frame(width: 316)
            }
        }
        .background(Theme.page)
        .onAppear {
            browser.start()
            // A link the probe could not read opens straight away, so the page can be inspected.
            if browser.addressText.isEmpty, CanonicalURL.isWebURL(model.urlText) {
                browser.load(model.urlText)
            }
        }
    }

    // MARK: Toolbar

    private var toolbar: some View {
        HStack(spacing: Metric.gap4) {
            IconButton(symbol: "chevron.backward", help: "Back") { browser.goBack() }
                .disabled(!browser.canGoBack)
            IconButton(symbol: "chevron.forward", help: "Forward") { browser.goForward() }
                .disabled(!browser.canGoForward)
            IconButton(symbol: browser.isLoading ? "xmark" : "arrow.clockwise",
                       help: browser.isLoading ? "Stop" : "Reload") { browser.reload() }

            addressField

            Button("Open in Safari") { browser.openInSafari() }
                .buttonStyle(.plain)
                .font(TypeScale.meta)
                .foregroundStyle(Theme.textSecondary)

            Spacer(minLength: Metric.gap8)

            HStack(spacing: Metric.gap4) {
                Text("\(browser.results.count) found")
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
                    .monospacedDigit()
                if browser.isLoading {
                    ProgressView(value: browser.progress)
                        .progressViewStyle(.linear)
                        .frame(width: 44)
                        .opacity(0.7)
                }
            }
        }
        .padding(.horizontal, Metric.gap12)
        .frame(height: 48)
        .background(Theme.page)
    }

    private var addressField: some View {
        HStack(spacing: Metric.gap8) {
            Image(systemName: browser.webView.url?.scheme == "https" ? "lock" : "globe")
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(Theme.textMuted)
            TextField("Search or enter an address", text: Binding(
                get: { browser.addressText },
                set: { browser.addressText = $0 }
            ))
            .textFieldStyle(.plain)
            .font(.system(size: 12, weight: .regular, design: .monospaced))
            .foregroundStyle(Theme.textPrimary)
            .focused($addressFocused)
            .onSubmit { browser.load(browser.addressText) }
        }
        .padding(.horizontal, Metric.gap8)
        .frame(maxWidth: .infinity)
        .frame(height: 28)
        .background(
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .fill(Theme.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(addressFocused ? Theme.accent.opacity(0.7) : Theme.hairlineStrong, lineWidth: 1)
        )
        .padding(.horizontal, Metric.gap8)
    }

    // MARK: Rail

    private var resultsRail: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Metric.gap12) {
                HStack {
                    SectionLabel(text: "Found on this page")
                    Spacer(minLength: 0)
                    if !visibleResults.isEmpty {
                        Button(allSelected ? "Clear" : "Select all") {
                            browser.selectAll(in: visibleResults)
                        }
                        .buttonStyle(.plain)
                        .font(TypeScale.meta)
                        .foregroundStyle(Theme.textSecondary)
                    }
                }
                Picker("", selection: $tab) {
                    ForEach(ResultsTab.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            .padding(.horizontal, Metric.gap16)
            .padding(.top, Metric.gap16)
            .padding(.bottom, Metric.gap12)

            Hairline()

            if visibleResults.isEmpty {
                EmptyStateView(symbol: "play.rectangle",
                               title: emptyTitle,
                               message: "Start playback on the page to find its media")
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(visibleResults) { media in
                            ResultRow(media: media,
                                      isSelected: browser.selectedURLs.contains(media.url)) {
                                browser.toggleSelection(media)
                            }
                            Hairline().padding(.leading, Metric.gap16)
                        }
                    }
                }
            }

            Hairline()
            HStack(spacing: Metric.gap12) {
                Text(selectionLabel)
                    .font(TypeScale.meta)
                    .foregroundStyle(Theme.textMuted)
                Spacer(minLength: 0)
                PrimaryButton(title: "Add \(browser.selectedMedia.count) downloads",
                              symbol: "plus",
                              isEnabled: !browser.selectedMedia.isEmpty) {
                    addSelected()
                }
            }
            .padding(Metric.gap16)
        }
        .background(Theme.card)
    }

    private var visibleResults: [SniffedMedia] {
        switch tab {
        case .media: browser.results.filter { $0.kind.isMedia }
        case .images: browser.results.filter { $0.kind == .image }
        case .links: browser.results.filter { $0.kind == .link }
        }
    }

    private var allSelected: Bool {
        !visibleResults.isEmpty && visibleResults.allSatisfy { browser.selectedURLs.contains($0.url) }
    }

    private var selectionLabel: String {
        let count = browser.selectedMedia.count
        return count == 0 ? "Nothing selected" : "\(count) selected"
    }

    private var emptyTitle: String {
        switch tab {
        case .media: "No media yet"
        case .images: "No images yet"
        case .links: "No media links yet"
        }
    }

    // MARK: Actions

    private func addSelected() {
        let media = browser.selectedMedia
        guard !media.isEmpty, model.engineReady else {
            if !model.engineReady { model.showOnboarding = true }
            return
        }
        let title = browser.pageTitle.isEmpty ? (browser.webView.url?.host() ?? "Media") : browser.pageTitle
        for item in media {
            var download = model.baseItem(url: item.url, title: title)
            download.extractor = item.host
            download.sizeHint = item.size
            var headers = ["Referer": item.pageURL, "User-Agent": browser.userAgent]
            if item.isManifest { headers["Accept"] = "*/*" }
            download.headers = headers
            model.commit(download)
        }
        browser.selectedURLs.removeAll()
        model.showToast("Added \(media.count) to the queue", kind: .success)
        model.section = .queue
    }
}

// MARK: - Result row

private struct ResultRow: View {
    var media: SniffedMedia
    var isSelected: Bool
    var action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: Metric.gap8) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(isSelected ? Theme.accent : Theme.textMuted)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: Metric.gap8) {
                        Text(media.kind.label)
                            .font(TypeScale.metaMedium)
                            .foregroundStyle(Theme.textSecondary)
                        Text(media.host)
                            .font(TypeScale.mono)
                            .foregroundStyle(Theme.textMuted)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if let size = media.size, size > 0 {
                            Text(size.byteSizeLabel)
                                .font(TypeScale.mono)
                                .foregroundStyle(Theme.textMuted)
                                .monospacedDigit()
                        }
                    }
                    Text(media.pathLabel)
                        .font(TypeScale.mono)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .padding(.horizontal, Metric.gap16)
            .padding(.vertical, Metric.gap8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isHovering ? Theme.raised.opacity(0.6) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(Motion.feedback, value: isHovering)
    }
}
