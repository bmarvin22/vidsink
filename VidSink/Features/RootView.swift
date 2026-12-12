import SwiftUI
import AppKit

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 220, ideal: Metric.sidebarWidth, max: 280)
        } detail: {
            detail
                .background(Theme.page)
                .overlay(alignment: .bottom) {
                    if let toast = model.toast {
                        ToastView(toast: toast,
                                  onAction: { handleToastAction(toast) },
                                  onDismiss: { model.dismissToast() })
                            .padding(.bottom, Metric.gap16)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
        }
        .navigationSplitViewStyle(.balanced)
        .background(Theme.page)
        .sheet(isPresented: $model.showOnboarding) {
            OnboardingView()
                .environment(model)
        }
        .sheet(item: $model.duplicatePrompt) { prompt in
            DuplicateSheet(prompt: prompt)
                .environment(model)
        }
        .sheet(isPresented: $model.showConfirmDestination) {
            ConfirmDestinationSheet(item: model.pendingDestinationItem)
                .environment(model)
        }
        .sheet(isPresented: $model.showPlaylistPicker) {
            PlaylistPickerSheet()
                .environment(model)
        }
        .onDrop(of: [.url, .fileURL, .plainText], isTargeted: nil) { providers in
            DropHandler.handle(providers) { text in
                model.handleIncomingText(text)
            }
            return true
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch model.section {
        case .downloads: MainView()
        case .queue: QueueView()
        case .library: LibraryView()
        case .settings: SettingsRootView()
        }
    }

    private func handleToastAction(_ toast: ToastMessage) {
        switch toast.actionTitle {
        case "Retry": model.retryFailed()
        case "Undo": model.undoPlaylistBatch()
        default: break
        }
        model.dismissToast()
    }
}

// MARK: - Sidebar

struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brand
                .padding(.horizontal, Metric.gap16)
                .padding(.top, Metric.gap12)
                .padding(.bottom, Metric.gap16)

            VStack(spacing: Metric.gap2) {
                ForEach(SidebarSection.allCases) { section in
                    SidebarRow(section: section,
                               isSelected: model.section == section,
                               badge: badge(for: section)) {
                        model.section = section
                    }
                }
            }
            .padding(.horizontal, Metric.gap8)

            if !model.activeItems.isEmpty || !model.recentProbes.isEmpty {
                recent
                    .padding(.top, Metric.gap24)
            }

            Spacer(minLength: Metric.gap16)

            statusFooter
                .padding(.horizontal, Metric.gap16)
                .padding(.bottom, Metric.gap12)
        }
        .glassSurface(cornerRadius: 0, fallback: Theme.sidebar)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var brand: some View {
        HStack(spacing: Metric.gap8) {
            VidSinkMark(size: 22)
            Text("VidSink")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: 0)
        }
    }

    private func badge(for section: SidebarSection) -> Int? {
        switch section {
        case .queue:
            let count = model.activeCount + model.queuedCount
            return count > 0 ? count : nil
        case .library:
            return nil
        default:
            return nil
        }
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: Metric.gap8) {
            SectionLabel(text: model.activeItems.isEmpty ? "Recent" : "In progress")
                .padding(.horizontal, Metric.gap16)
            VStack(spacing: Metric.gap2) {
                if model.activeItems.isEmpty {
                    ForEach(model.recentProbes.prefix(3), id: \.self) { probe in
                        Button {
                            model.runProbe(probe.webpageURL ?? "")
                        } label: {
                            HStack(spacing: Metric.gap8) {
                                ThumbnailView(url: probe.bestThumbnailURL, cornerRadius: 4)
                                    .frame(width: 30, height: 17)
                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                Text(probe.displayTitle)
                                    .font(TypeScale.meta)
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, Metric.gap8)
                            .frame(height: 28)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    ForEach(model.activeItems.prefix(3)) { item in
                        HStack(spacing: Metric.gap8) {
                            ThumbnailView(url: item.thumbnailURL.flatMap(URL.init(string:)), cornerRadius: 4)
                                .frame(width: 30, height: 17)
                            Text(item.title)
                                .font(TypeScale.meta)
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            Text("\(Int(item.progress * 100))%")
                                .font(TypeScale.mono)
                                .foregroundStyle(Theme.textMuted)
                                .monospacedDigit()
                        }
                        .padding(.horizontal, Metric.gap8)
                        .frame(height: 28)
                    }
                }
            }
            .padding(.horizontal, Metric.gap8)
        }
    }

    private var statusFooter: some View {
        VStack(alignment: .leading, spacing: Metric.gap4) {
            Hairline()
                .padding(.bottom, Metric.gap8)
            HStack(spacing: Metric.gap8) {
                StatusDot(color: model.engineReady ? Theme.success : Theme.danger)
                Text(model.engineReady ? "yt-dlp \(model.ytDlpVersion ?? "")" : "Engine missing")
                    .font(TypeScale.mono)
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(1)
            }
            Text(model.diskFreeLabel)
                .font(TypeScale.mono)
                .foregroundStyle(Theme.textMuted)
        }
    }
}

private struct SidebarRow: View {
    var section: SidebarSection
    var isSelected: Bool
    var badge: Int?
    var action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: section.symbol)
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
                    .frame(width: 16)
                Text(section.title)
                    .font(TypeScale.body)
                    .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
                Spacer(minLength: 0)
                if let badge {
                    Text("\(badge)")
                        .font(TypeScale.mono)
                        .foregroundStyle(Theme.textMuted)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(isSelected ? Theme.raised : (isHovering ? Theme.raised.opacity(0.5) : Color.clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(Motion.feedback, value: isHovering)
    }
}

// MARK: - Drag and drop of links and files

enum DropHandler {
    static func handle(_ providers: [NSItemProvider], completion: @escaping (String) -> Void) {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier("public.file-url") {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url, url.isFileURL,
                          let text = try? String(contentsOf: url, encoding: .utf8) else { return }
                    DispatchQueue.main.async { completion(text) }
                }
            } else if provider.canLoadObject(ofClass: URL.self) {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    DispatchQueue.main.async { completion(url.absoluteString) }
                }
            } else {
                _ = provider.loadObject(ofClass: NSString.self) { object, _ in
                    guard let text = object as? String else { return }
                    DispatchQueue.main.async { completion(text) }
                }
            }
        }
    }
}
