//
//  FolderExpansionView.swift
//  OrbitPad
//
//  The panel and grid use a single transition from the home icon.
//

import AppKit
import SwiftUI

struct FolderExpansionView: View {
    enum CloseRequest { case escapeOrBackground, closeButton }

    @ObservedObject var viewModel: OrbitPadViewModel
    let folder: FolderItem
    let mode: LaunchpadMode
    let heroPresented: Bool
    let expanded: Bool
    let onReady: () -> Void
    let sourceFrame: CGRect?
    let onRequestClose: (CloseRequest) -> Void
    var onLaunchApp: (AppItem) -> Void
    @Bindable var drag: GridDragSession
    private var draggedID: String? { drag.item?.app?.id }
    let scroll: GridScrollState
    let onDragScroll: () -> Void
    private var displayedChildren: [AppItem] { drag.folderPreview ?? folder.children }
    @State private var firstVisibleIndex = 0

    private var editingName: Bool { viewModel.isRenamingFolder }
    @State private var nameDraft: String
    @State private var renderedNameSize: CGSize = .zero
    @State private var pressedAppId: String?
    @State private var selectedAppId: String?
    @FocusState private var nameFieldFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var settings: AppSettings

    init(
        viewModel: OrbitPadViewModel,
        folder: FolderItem,
        mode: LaunchpadMode,
        heroPresented: Bool,
        expanded: Bool,
        onReady: @escaping () -> Void,
        sourceFrame: CGRect?,
        onRequestClose: @escaping (CloseRequest) -> Void,
        onLaunchApp: @escaping (AppItem) -> Void,
        drag: GridDragSession,
        scroll: GridScrollState,
        onDragScroll: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.folder = folder
        self.mode = mode
        self.heroPresented = heroPresented
        self.expanded = expanded
        self.onReady = onReady
        self.sourceFrame = sourceFrame
        self.onRequestClose = onRequestClose
        self.onLaunchApp = onLaunchApp
        self.drag = drag
        self.scroll = scroll
        self.onDragScroll = onDragScroll
        _nameDraft = State(initialValue: folder.name)
    }

    var body: some View {
        GeometryReader { proxy in
            let metrics = FolderPanelMetrics(size: proxy.size, itemCount: folder.children.count, iconPreference: settings.iconSize)
            let shell = metrics.shell(from: sourceFrame, progress: expanded || reduceMotion ? 1 : 0)

            ZStack {
                // While renaming, only the field and the explicit close button
                // intercept taps. Other clicks cancel the draft.
                Color.clear
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { point in
                        guard heroPresented else { return }
                        if !editingName, metrics.nameBounds(for: renderedNameSize).contains(point) { return }
                        onRequestClose(.escapeOrBackground)
                    }

                folderPanel(shell: shell, metrics: metrics)
                    .allowsHitTesting(!editingName)
                    .accessibilityHidden(editingName)
                    .zIndex(1)

                folderTitle(shell: shell, width: metrics.titleWidth)
                    .zIndex(2)

                closeButton
                    .position(metrics.closeCenter)
                    .environment(\.layoutDirection, .leftToRight)
                    .modifier(FolderFade(progress: expanded ? 1 : 0, layer: .close, reduceMotion: reduceMotion))
                    .allowsHitTesting(isInteractive && !drag.isDragging)
                    .accessibilityHidden(!isInteractive)
                    .zIndex(3)
            }
            .onReceive(NotificationCenter.default.publisher(for: .orbitPadMoveFolderSelection)) { notification in
                guard let keyCode = notification.object as? Int else { return }
                moveKeyboardSelection(keyCode: keyCode, metrics: metrics)
            }
            .onReceive(NotificationCenter.default.publisher(for: .orbitPadScrollToEnd)) { notification in
                guard isInteractive, !editingName, draggedID == nil else { return }
                selectedAppId = nil
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.24)) {
                    scroll.scroll(to: notification.object as? Bool == true ? scroll.limit : 0)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .orbitPadActivateFolderSelection)) { _ in
                // A paged folder routes Return through its own motion state.
                guard !metrics.requiresScrolling || settings.scrollDirection == .vertical else { return }
                activateKeyboardSelection()
            }
        }
        .onAppear { if heroPresented { onReady() } }
        .task(id: pressedAppId) {
            guard let id = pressedAppId, let app = folder.children.first(where: { $0.id == id }) else { return }
            do { try await Task.sleep(for: .seconds(FolderModeAnimation.folderLaunchDelay)) }
            catch { return }
            guard !Task.isCancelled, pressedAppId == id else { return }
            onLaunchApp(app)
        }
        .onChange(of: isInteractive) { _, active in
            if !active { pressedAppId = nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: .orbitPadWillDismissPanel)) { _ in
            pressedAppId = nil
        }
        .onChange(of: heroPresented) { _, presented in
            if presented {
                onReady()
            } else {
                selectedAppId = nil
                drag.folderPage = 0
                firstVisibleIndex = 0
                pressedAppId = nil
            }
        }
        .onChange(of: folder.children.map(\.id)) { _, childIds in
            if let selectedAppId, !childIds.contains(selectedAppId) {
                self.selectedAppId = nil
            }
        }
    }

    private func folderPanel(shell: FolderShell, metrics: FolderPanelMetrics) -> some View {
        let panelRect = shell.destination
        let source = shell.source
        let atRest = expanded || reduceMotion
        let center = atRest ? panelRect : source
        let progress: CGFloat = expanded ? 1 : 0
        let scale = metrics.collapsedScale(from: source)

        return ZStack {
            FolderBackdrop(appearance: settings.launcherAppearance, shell: shell, expanded: expanded)
                .opacity(reduceMotion && !expanded ? 0 : 1)

            if !metrics.requiresScrolling {
                // The same images travel all the way to their thumbnail slots.
                // No second preview grid appears as the folder lands.
                let thumbnail = FolderThumbnailLayout(bounds: source, count: folder.children.count)
                ZStack {
                    ForEach(Array(displayedChildren.enumerated()), id: \.element.id) { index, app in
                        let preview = index < 9 && !reduceMotion
                        let target = metrics.iconCenter(at: index, vertical: false, offset: 0, rtl: false)
                        let compact = preview ? thumbnail.center(index) : CGPoint(x: source.midX, y: source.midY)
                        let point = atRest ? target : compact
                        let factor = atRest ? 1 : (preview ? thumbnail.edge / metrics.iconSize : scale)
                        folderAppIcon(app, metrics: metrics)
                            .scaleEffect(factor)
                            .offset(x: point.x - metrics.size.width / 2,
                                    y: point.y - metrics.size.height / 2 + FolderPanelMetrics.iconCenterOffset * factor)
                            .modifier(FolderRowSeparation(progress: progress, rowOffset: compact.y - source.midY))
                            .modifier(FolderFade(progress: preview ? 1 : progress, layer: .grid, reduceMotion: reduceMotion))
                    }
                }
                .frame(width: metrics.size.width, height: metrics.size.height)
                .animation(reduceMotion ? nil : GridDragConfiguration.reorderAnimation, value: displayedChildren.map(\.id))
                .allowsHitTesting(isInteractive)
            } else {
                // A scrolled page may contain none of the thumbnail apps.
                // Keep the scroll view at its final size and preserve its offset.
                if !reduceMotion {
                    FolderPreviewGridView(apps: Array(folder.children.prefix(9)), size: source.width)
                        .scaleEffect(expanded ? min(2.4, min(panelRect.width, panelRect.height) / source.width) : 1)
                        .position(x: center.midX, y: center.midY)
                        .modifier(FolderFade(progress: progress, layer: .preview, reduceMotion: false))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                scrollingContents(metrics)
                    .frame(width: panelRect.width, height: panelRect.height)
                    .clipShape(RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .continuous))
                    .scaleEffect(atRest ? 1 : scale)
                    .position(x: center.midX, y: center.midY)
                    .modifier(FolderFade(progress: progress, layer: .grid, reduceMotion: reduceMotion))
                    .allowsHitTesting(isInteractive)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func scrollingContents(_ metrics: FolderPanelMetrics) -> some View {
        // Capture the projection once. A deferred page builder may run after
        // the drag session has changed folders or cleared its preview.
        let children = displayedChildren
        if settings.scrollDirection == .vertical {
            ContinuousScrollView(state: scroll, selectedID: selectedAppId, onScroll: { offset in
                let row = max(0, offset - metrics.verticalPadding + metrics.itemHeight / 2)
                firstVisibleIndex = Int(row / (metrics.itemHeight + metrics.rowSpacing)) * metrics.columnCount
                onDragScroll()
            }, onManualScroll: { selectedAppId = nil }) {
                folderGrid(children[...], metrics: metrics)
            }
        } else {
            FolderPages(metrics: metrics, page: $drag.folderPage, enabled: isInteractive && !editingName, drag: drag,
                        clearSelection: { selectedAppId = nil },
                        activateSelection: activateKeyboardSelection,
                        startsOnItem: { point in
                            metrics.dragSource(at: point, children: children, page: drag.folderPage,
                                               vertical: false, offset: 0, rtl: settings.layoutDirection == .rightToLeft) != nil
                        }) { index in
                folderGrid(children[metrics.pageRange(index).clamped(to: children.indices)], metrics: metrics, paged: true)
            }
            .onChange(of: selectedAppId) { _, id in
                guard let id, let index = folder.children.firstIndex(where: { $0.id == id }) else { return }
                drag.folderPage = index / metrics.pageCapacity
            }
        }
    }

    private func folderGrid(_ apps: ArraySlice<AppItem>, metrics: FolderPanelMetrics, paged: Bool = false) -> some View {
        LazyVGrid(columns: metrics.columns, spacing: metrics.rowSpacing) {
            ForEach(apps) { app in
                folderAppIcon(app, metrics: metrics)
            }
        }
        .animation(reduceMotion ? nil : GridDragConfiguration.reorderAnimation, value: apps.map(\.id))
        .padding(.horizontal, metrics.horizontalPadding)
        .frame(minHeight: paged ? metrics.pageGridHeight : metrics.centeredGridHeight,
               alignment: paged ? .top : .center)
        .padding(.vertical, metrics.verticalPadding)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func folderAppIcon(_ app: AppItem, metrics: FolderPanelMetrics) -> some View {
        if app.isHidden {
            Color.clear.frame(width: metrics.itemWidth, height: metrics.itemHeight)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            FolderAppIcon(app: app, metrics: metrics, expanded: expanded, interactive: isInteractive,
                          selected: selectedAppId == app.id, pressed: pressedAppId == app.id,
                          lifted: draggedID == app.id, launch: launch)
                .equatable()
        }
    }

    private func headerIcon(_ symbol: String, diameter: CGFloat, font: Font) -> some View {
        Image(systemName: symbol)
            .font(font)
            .foregroundStyle(.white)
            .frame(width: diameter, height: diameter)
            .background { LauncherGlass(shape: Circle(), surface: .control) }
            .modifier(LauncherControlAppearance())
            .environment(\.lightLauncherHeader, scheme == .light)
    }

    private var closeButton: some View {
        Button {
            onRequestClose(.closeButton)
        } label: {
            headerIcon("xmark", diameter: FolderPanelMetrics.closeSize, font: .system(size: 13, weight: .semibold))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(settings.text(.closeFolder) + (editingName ? "" : " (Esc)"))
        .accessibilityLabel(settings.text(.closeFolder))
        .accessibilityIdentifier("folder.close")
    }

    @ViewBuilder
    private func folderTitle(shell: FolderShell, width: CGFloat) -> some View {
        Group {
            if editingName {
                TextField(settings.text(.folderPlaceholder), text: $nameDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .focused($nameFieldFocused)
                    .onSubmit(commitFolderName)
                    .padding(.horizontal, 16)
                    .frame(height: 42)
                    .background { LauncherFieldBackground(focused: nameFieldFocused) }
                    .modifier(LauncherControlAppearance())
                    .accessibilityIdentifier("folder.name")
            } else {
                Text(folder.name)
                    .font(.system(size: 30, weight: .semibold))
                    .modifier(LauncherGlassCaption())
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityAddTraits(.isHeader)
                    // Measure before adding the pencil and centering padding.
                    // Empty space in the editor's wider frame dismisses the folder.
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { renderedNameSize = $0 }
                    // Symmetric padding keeps the text centered. Only the
                    // trailing edge of the rendered name and pencil edit it.
                    .padding(.horizontal, FolderPanelMetrics.editSize + FolderPanelMetrics.editGap)
                    .overlay(alignment: .trailing) {
                        Button(action: beginEditingFolderName) {
                            headerIcon("pencil", diameter: FolderPanelMetrics.editSize, font: .system(size: 15, weight: .medium))
                                .padding(.leading, FolderPanelMetrics.editGap + 10)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(settings.text(.renameFolder))
                        .accessibilityLabel(settings.text(.renameFolder))
                        .accessibilityIdentifier("folder.rename")
                    }
            }
        }
        .frame(width: width, height: 40)
        .position(shell.titleCenter)
        .modifier(FolderFade(progress: expanded ? 1 : 0, layer: .title, reduceMotion: reduceMotion))
        .allowsHitTesting(isInteractive && !drag.isDragging)
        .onChange(of: editingName) { _, editing in
            nameFieldFocused = editing
        }
    }

    private var isInteractive: Bool {
        if case .folder(let id) = mode {
            return id == folder.id
        }
        return false
    }

    private func beginEditingFolderName() {
        guard isInteractive, !drag.isDragging else { return }
        nameDraft = folder.name
        viewModel.beginFolderRename(folder.id)
    }

    private func commitFolderName() {
        guard viewModel.endFolderRename() else { return }
        let name = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != folder.name else { return }
        viewModel.rename(folder: folder.id, to: name)
    }

    private func launch(_ app: AppItem) {
        guard isInteractive, !editingName, draggedID == nil, pressedAppId == nil else { return }
        selectedAppId = nil
        pressedAppId = app.id
    }

    private func moveKeyboardSelection(keyCode: Int, metrics: FolderPanelMetrics) {
        guard isInteractive, !editingName, draggedID == nil, !folder.children.isEmpty else { return }

        guard let direction = OrbitPadViewModel.MoveDirection(
            keyCode: keyCode, rightToLeft: settings.effectiveLanguage.isRightToLeft
        ) else { return }

        let currentIndex = selectedAppId.flatMap { selectedId in
            folder.children.firstIndex(where: { $0.id == selectedId })
        }
        let start = settings.scrollDirection == .vertical ? firstVisibleIndex : drag.folderPage * metrics.pageCapacity
        guard let nextIndex = OrbitPadViewModel.nextGridItemIndex(
            current: currentIndex,
            count: folder.children.count,
            columns: metrics.columnCount,
            direction: direction,
            start: metrics.requiresScrolling ? start : 0,
            selectable: { !folder.children[$0].isHidden }
        ) else { return }
        selectedAppId = folder.children[nextIndex].id
    }

    private func activateKeyboardSelection() {
        guard isInteractive,
              let selectedAppId,
              let app = folder.children.first(where: { $0.id == selectedAppId }) else { return }
        launch(app)
    }

}

/// Slot positions animate independently. Moving a neighbor does not change
/// this app's image, caption, accessibility actions or context menu.
private struct FolderAppIcon: View, Equatable {
    let app: AppItem
    let metrics: FolderPanelMetrics
    let expanded: Bool
    let interactive: Bool
    let selected: Bool
    let pressed: Bool
    let lifted: Bool
    let launch: (AppItem) -> Void
    @Environment(\.newAppIDs) private var newAppIDs
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var icons: IconCache
    @EnvironmentObject private var settings: AppSettings

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.app == rhs.app && lhs.metrics == rhs.metrics && lhs.expanded == rhs.expanded
            && lhs.interactive == rhs.interactive && lhs.selected == rhs.selected
            && lhs.pressed == rhs.pressed && lhs.lifted == rhs.lifted
    }

    var body: some View {
        VStack(spacing: 5) {
            Image(nsImage: icons.appIcon(for: app))
                .resizable()
                .scaledToFit()
                .frame(width: metrics.iconSize, height: metrics.iconSize)
                .overlay(alignment: .topTrailing) {
                    if newAppIDs.contains(app.id) {
                        NewAppBadge().modifier(FolderFade(progress: expanded ? 1 : 0, layer: .grid, reduceMotion: reduceMotion))
                    }
                }
                .contentShape(LaunchIconShape())
                .onTapGesture { launch(app) }

            Text(app.displayName)
                .font(.system(size: metrics.labelSize))
                .modifier(LauncherGlassCaption())
                .lineLimit(1)
                .truncationMode(.middle)
                .contentShape(Rectangle())
                .onTapGesture { launch(app) }
                .frame(height: FolderPanelMetrics.labelHeight)
                .modifier(FolderFade(progress: expanded ? 1 : 0, layer: .grid, reduceMotion: reduceMotion))
        }
        .frame(width: metrics.itemWidth, height: metrics.itemHeight)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(expanded && selected ? Color.accentColor.opacity(0.22) : .clear)
        )
        .scaleEffect(!reduceMotion && pressed ? 0.96 : 1)
        .animation(reduceMotion ? nil : LaunchpadAnimation.launchPressAnimation, value: pressed)
        .opacity(lifted ? 0 : 1)
        .transaction { if lifted { $0.animation = nil } }
        .contextMenu {
            Button(settings.text(.open)) { launch(app) }
            AppPinButton(app: app)
            Button(settings.text(.showInFinder)) { LauncherService.showInFinder(app.bundleURL) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(newAppIDs.contains(app.id) ? settings.text(.newlyInstalled) + ", " + app.displayName : app.displayName)
        .accessibilityHint(settings.format(.appHint, app.displayName))
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
        .accessibilityAction { launch(app) }
        .accessibilityActions { AppPinButton(app: app) }
        .help(app.displayName)
    }

}
