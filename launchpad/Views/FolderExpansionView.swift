//
//  FolderExpansionView.swift
//  OrbitPad
//
//  Folder Hero transition: the shell and compact 3x3 preview retain shared
//  geometry while the full grid is introduced only after the shell expands.
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct FolderExpansionView: View {
    @ObservedObject var viewModel: OrbitPadViewModel
    let folder: FolderItem
    let mode: LaunchpadMode
    let heroPresented: Bool
    let sourceFrame: CGRect?
    var onRequestClose: () -> Void
    var onLaunchApp: (AppItem) -> Void
    var onBeginAppDrag: (AppItem) -> Void
    var onEjectApp: (AppItem) -> Void

    @State private var editingName = false
    @State private var nameDraft: String
    @State private var shellExpanded = false
    @State private var previewVisible = true
    @State private var contentVisible = false
    @State private var titleVisible = false
    @State private var pressedAppId: String?
    @State private var selectedAppId: String?
    @State private var draggedAppId: String?
    @State private var ejectionCoordinator = FolderEjectionCoordinator()
    @State private var transitionGeneration = 0
    @FocusState private var nameFieldFocused: Bool
    @EnvironmentObject private var settings: AppSettings

    init(
        viewModel: OrbitPadViewModel,
        folder: FolderItem,
        mode: LaunchpadMode,
        heroPresented: Bool,
        sourceFrame: CGRect?,
        onRequestClose: @escaping () -> Void,
        onLaunchApp: @escaping (AppItem) -> Void,
        onBeginAppDrag: @escaping (AppItem) -> Void,
        onEjectApp: @escaping (AppItem) -> Void
    ) {
        self.viewModel = viewModel
        self.folder = folder
        self.mode = mode
        self.heroPresented = heroPresented
        self.sourceFrame = sourceFrame
        self.onRequestClose = onRequestClose
        self.onLaunchApp = onLaunchApp
        self.onBeginAppDrag = onBeginAppDrag
        self.onEjectApp = onEjectApp
        _nameDraft = State(initialValue: folder.name)
    }

    var body: some View {
        GeometryReader { proxy in
            let metrics = FolderPanelMetrics(size: proxy.size, itemCount: folder.children.count)
            let panelRect = metrics.panelRect

            ZStack {
                Color.clear
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onRequestClose)
                    .onDrop(
                        of: [.plainText],
                        delegate: FolderEjectionDropDelegate(
                            panelRect: panelRect,
                            coordinator: ejectionCoordinator,
                            onArmEjection: armFolderEjection,
                            onCancelEjection: cancelFolderEjection
                        )
                    )

                if showsHeroPanel {
                    folderPanel(panelRect: panelRect, metrics: metrics)
                        .zIndex(1)
                }

                folderTitle(panelRect: panelRect, width: metrics.titleWidth)
                    .zIndex(2)
            }
            .onReceive(NotificationCenter.default.publisher(for: .orbitPadMoveFolderSelection)) { notification in
                guard let keyCode = notification.object as? Int else { return }
                moveKeyboardSelection(keyCode: keyCode, columns: metrics.columnCount)
            }
            .onReceive(NotificationCenter.default.publisher(for: .orbitPadActivateFolderSelection)) { _ in
                activateKeyboardSelection()
            }
        }
        .onAppear(perform: beginDetailsPresentation)
        .onChange(of: mode) { _, newMode in
            if case .closingFolder(let id) = newMode, id == folder.id {
                beginContentDismissal()
            }
        }
        .onChange(of: heroPresented) { _, isPresented in
            if !isPresented {
                beginHeroCollapse()
            }
        }
        .onDisappear {
            transitionGeneration += 1
            selectedAppId = nil
            cancelFolderEjection()
        }
        .onChange(of: folder.children.map(\.id)) { _, childIds in
            if let selectedAppId, !childIds.contains(selectedAppId) {
                self.selectedAppId = nil
            }
        }
    }

    private var showsHeroPanel: Bool {
        switch mode {
        case .openingFolder(let id), .folder(let id):
            return heroPresented && id == folder.id
        case .closingFolder(let id):
            return id == folder.id
        case .home, .switchingFolder:
            return false
        }
    }

    private func folderPanel(panelRect: CGRect, metrics: FolderPanelMetrics) -> some View {
        let shellRect = shellExpanded ? panelRect : sourceRect(for: panelRect)
        let previewEdge = shellExpanded
            ? metrics.previewSize
            : sourcePreviewSize(for: panelRect)

        return ZStack {
            ZStack {
                RoundedRectangle(cornerRadius: shellCornerRadius(metrics), style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: shellCornerRadius(metrics), style: .continuous)
                            .fill(Color(red: 0.44, green: 0.42, blue: 0.39).opacity(0.12))
                    }
                    .opacity(shellExpanded ? 1 : 0)

                RoundedRectangle(cornerRadius: shellCornerRadius(metrics), style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.55))
                    .opacity(shellExpanded ? 0 : 1)

                RoundedRectangle(cornerRadius: shellCornerRadius(metrics), style: .continuous)
                    .stroke(
                        Color.white.opacity(shellExpanded ? 0.16 : 0.15),
                        lineWidth: shellExpanded ? 0.8 : max(0.8, shellRect.width / 86)
                    )
            }
            .frame(width: shellRect.width, height: shellRect.height)
            .clipShape(
                RoundedRectangle(cornerRadius: shellCornerRadius(metrics), style: .continuous)
            )
            .shadow(
                color: .black.opacity(shellExpanded ? 0.22 : 0.15),
                radius: shellExpanded ? 18 : 8,
                y: shellExpanded ? 9 : 4
            )
            .position(x: shellRect.midX, y: shellRect.midY)
            .contentShape(
                RoundedRectangle(cornerRadius: shellCornerRadius(metrics), style: .continuous)
            )
            .allowsHitTesting(isInteractive)
            .onTapGesture { }

            FolderPreviewGridView(
                apps: Array(folder.children.prefix(9)),
                size: previewEdge
            )
                .scaleEffect(previewVisible ? 1 : 1.04)
                .opacity(previewVisible ? 1 : 0)
                .position(x: shellRect.midX, y: shellRect.midY)
                .allowsHitTesting(false)

            ZStack {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(
                        columns: metrics.columns,
                        alignment: .center,
                        spacing: metrics.rowSpacing
                    ) {
                        ForEach(folder.children) { app in
                            folderAppIcon(app, metrics: metrics)
                        }
                    }
                    .padding(.horizontal, metrics.horizontalPadding)
                    .frame(
                        minHeight: metrics.centeredGridHeight,
                        alignment: .center
                    )
                    .padding(.vertical, metrics.verticalPadding)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .scaleEffect(contentVisible ? 1 : 0.985)
                    .offset(y: contentVisible || LaunchpadAnimation.reduceMotion ? 0 : 2)
                    .opacity(contentVisible ? 1 : 0)
                }
                .scrollIndicators(.hidden)
            }
            .frame(width: panelRect.width, height: panelRect.height)
            .clipShape(RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .continuous))
            .compositingGroup()
            .contentShape(RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .continuous))
            .scaleEffect(
                x: shellExpanded ? 1 : sourceScaleX(for: panelRect),
                y: shellExpanded ? 1 : sourceScaleY(for: panelRect),
                anchor: .center
            )
            .offset(
                x: shellExpanded ? 0 : sourceOffsetX(for: panelRect),
                y: shellExpanded ? 0 : sourceOffsetY(for: panelRect)
            )
            .position(x: panelRect.midX, y: panelRect.midY)
            .allowsHitTesting(isInteractive)
            .onTapGesture { }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .simultaneousGesture(
            SpatialTapGesture().onEnded { value in
                guard isInteractive, !panelRect.contains(value.location) else { return }
                onRequestClose()
            }
        )
    }

    private func folderAppIcon(_ app: AppItem, metrics: FolderPanelMetrics) -> some View {
        return VStack(spacing: 5) {
            Image(nsImage: IconCache.shared.appIcon(for: app))
                .resizable()
                .scaledToFit()
                .frame(width: metrics.iconSize, height: metrics.iconSize)
                .shadow(color: .black.opacity(0.26), radius: 3, y: 2)

            Text(app.displayName)
                .font(.system(size: metrics.labelSize))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.55), radius: 1, y: 1)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: metrics.itemWidth)
        }
        .frame(width: metrics.itemWidth, height: metrics.itemHeight)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(selectedAppId == app.id ? Color.white.opacity(0.12) : .clear)
        )
        .scaleEffect(pressedAppId == app.id ? 0.96 : 1)
        .contentShape(Rectangle())
        .onTapGesture { launch(app) }
        .onDrag {
            pressedAppId = nil
            draggedAppId = app.id
            ejectionCoordinator.beginDragging(childId: app.id)
            onBeginAppDrag(app)
            return NSItemProvider(object: "orbitpad-folder-app:\(app.id)" as NSString)
        } preview: {
            Image(nsImage: IconCache.shared.appIcon(for: app))
                .resizable()
                .scaledToFit()
                .frame(width: metrics.iconSize, height: metrics.iconSize)
                .shadow(color: .black.opacity(0.28), radius: 4, y: 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.displayName)
        .accessibilityHint(settings.format(.appHint, app.displayName))
        .accessibilityAddTraits(selectedAppId == app.id ? .isSelected : [])
    }

    @ViewBuilder
    private func folderTitle(panelRect: CGRect, width: CGFloat) -> some View {
        Group {
            if editingName {
                TextField(settings.text(.folderPlaceholder), text: $nameDraft)
                .textFieldStyle(.plain)
                .font(.system(size: 40, weight: .medium))
                .foregroundStyle(.white)
                .tint(.white)
                .multilineTextAlignment(.center)
                .focused($nameFieldFocused)
                .onSubmit(commitFolderName)
            } else {
                Text(folder.name)
                    .font(.system(size: 40, weight: .medium))
                    .foregroundStyle(.white.opacity(0.96))
                    .shadow(color: .black.opacity(0.45), radius: 1.5, y: 1)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: beginEditingFolderName)
            }
        }
        .frame(width: width, height: 56)
        .position(x: panelRect.midX, y: panelRect.minY - 56)
        .offset(y: titleVisible || LaunchpadAnimation.reduceMotion ? 0 : 4)
        .opacity(titleVisible ? 1 : 0)
        .allowsHitTesting(isInteractive)
        .onChange(of: nameFieldFocused) { wasFocused, isFocused in
            if wasFocused && !isFocused && editingName {
                commitFolderName()
            }
        }
    }

    private var isInteractive: Bool {
        if case .folder(let id) = mode {
            return id == folder.id
        }
        return false
    }

    private func beginDetailsPresentation() {
        transitionGeneration += 1
        let generation = transitionGeneration
        shellExpanded = false
        previewVisible = true
        contentVisible = false
        titleVisible = false

        DispatchQueue.main.async {
            guard generation == transitionGeneration else { return }
            withAnimation(FolderModeAnimation.heroOpen) {
                shellExpanded = true
            }
        }

        schedule(after: FolderModeAnimation.previewFadeDelay, generation: generation) {
            withAnimation(FolderModeAnimation.previewFadeOut) {
                previewVisible = false
            }
        }

        schedule(after: FolderModeAnimation.contentRevealDelay, generation: generation) {
            withAnimation(FolderModeAnimation.contentOpen) {
                contentVisible = true
            }
        }

        schedule(after: FolderModeAnimation.titleRevealDelay, generation: generation) {
            withAnimation(FolderModeAnimation.detailsOpen) {
                titleVisible = true
            }
        }
    }

    private func beginEditingFolderName() {
        guard isInteractive else { return }
        nameDraft = folder.name
        editingName = true
        DispatchQueue.main.async {
            nameFieldFocused = true
        }
    }

    private func commitFolderName() {
        guard editingName else { return }
        viewModel.rename(folder: folder.id, to: nameDraft)
        editingName = false
        nameFieldFocused = false
    }

    private func beginContentDismissal() {
        transitionGeneration += 1
        let generation = transitionGeneration
        withAnimation(FolderModeAnimation.detailsClose) {
            titleVisible = false
            contentVisible = false
        }

        // Let the full app grid clear before restoring the compact preview.
        // Otherwise both icon sets remain visible while the shell is already
        // approaching its source frame, which makes the final frames look busy.
        schedule(after: FolderModeAnimation.closePreviewRevealDelay, generation: generation) {
            withAnimation(FolderModeAnimation.previewFadeIn) {
                previewVisible = true
            }
        }
        schedule(after: FolderModeAnimation.closeContentLead, generation: generation) {
            beginHeroCollapse()
        }
        editingName = false
    }

    private func beginHeroCollapse() {
        withAnimation(FolderModeAnimation.heroClose) {
            shellExpanded = false
        }
    }

    private func schedule(
        after delay: TimeInterval,
        generation: Int,
        action: @escaping () -> Void
    ) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard generation == transitionGeneration else { return }
            action()
        }
    }

    private func shellCornerRadius(_ metrics: FolderPanelMetrics) -> CGFloat {
        guard !shellExpanded, let sourceFrame else { return metrics.cornerRadius }
        return sourceFrame.width * (26.0 / 116.0)
    }

    private func sourceRect(for panelRect: CGRect) -> CGRect {
        guard let sourceFrame else {
            let edge = min(panelRect.width, panelRect.height) * 0.16
            return CGRect(
                x: panelRect.midX - edge / 2,
                y: panelRect.midY - edge / 2,
                width: edge,
                height: edge
            )
        }
        return sourceFrame
    }

    private func sourcePreviewSize(for panelRect: CGRect) -> CGFloat {
        sourceRect(for: panelRect).width * (84.0 / 116.0)
    }

    private func sourceScaleX(for panelRect: CGRect) -> CGFloat {
        guard let sourceFrame, panelRect.width > 0 else { return 0.08 }
        return max(sourceFrame.width / panelRect.width, 0.01)
    }

    private func sourceScaleY(for panelRect: CGRect) -> CGFloat {
        guard let sourceFrame, panelRect.height > 0 else { return 0.08 }
        return max(sourceFrame.height / panelRect.height, 0.01)
    }

    private func sourceOffsetX(for panelRect: CGRect) -> CGFloat {
        guard let sourceFrame else { return 0 }
        return sourceFrame.midX - panelRect.midX
    }

    private func sourceOffsetY(for panelRect: CGRect) -> CGFloat {
        guard let sourceFrame else { return 0 }
        return sourceFrame.midY - panelRect.midY
    }

    private func launch(_ app: AppItem) {
        guard isInteractive else { return }
        selectedAppId = nil
        pressedAppId = app.id
        DispatchQueue.main.asyncAfter(deadline: .now() + FolderModeAnimation.folderLaunchDelay) {
            guard pressedAppId == app.id else { return }
            onLaunchApp(app)
        }
    }

    private func moveKeyboardSelection(keyCode: Int, columns: Int) {
        guard isInteractive, !folder.children.isEmpty else { return }

        let direction: OrbitPadViewModel.MoveDirection
        switch keyCode {
        case 123: direction = .left
        case 124: direction = .right
        case 125: direction = .down
        case 126: direction = .up
        default: return
        }

        let currentIndex = selectedAppId.flatMap { selectedId in
            folder.children.firstIndex(where: { $0.id == selectedId })
        }
        guard let nextIndex = OrbitPadViewModel.nextGridItemIndex(
            current: currentIndex,
            count: folder.children.count,
            columns: columns,
            direction: direction
        ) else { return }
        selectedAppId = folder.children[nextIndex].id
    }

    private func activateKeyboardSelection() {
        guard isInteractive,
              let selectedAppId,
              let app = folder.children.first(where: { $0.id == selectedAppId }) else { return }
        launch(app)
    }

    private func ejectFromFolder(_ childId: String) {
        guard isInteractive,
              draggedAppId == childId,
              let app = folder.children.first(where: { $0.id == childId }) else { return }
        cancelFolderEjection()
        draggedAppId = nil
        pressedAppId = nil
        onEjectApp(app)
    }

    private func armFolderEjection(_ childId: String) {
        guard isInteractive,
              draggedAppId == childId,
              ejectionCoordinator.draggedChildId == childId else { return }

        ejectionCoordinator.arm(childId: childId) {
            guard draggedAppId == childId else { return }
            ejectFromFolder(childId)
        }
    }

    private func cancelFolderEjection() {
        ejectionCoordinator.cancel()
    }

}

private enum FolderDragConfiguration {
    /// Matches the deliberate pause used by classic Launchpad before a child
    /// leaves its folder. Brief excursions outside the panel do not eject it.
    static let ejectionDelay: TimeInterval = 0.5
}

private final class FolderEjectionCoordinator {
    private var task: Task<Void, Never>?
    private var candidateId: String?
    private(set) var draggedChildId: String?

    func beginDragging(childId: String) {
        cancel()
        draggedChildId = childId
    }

    func arm(childId: String, action: @escaping @MainActor () -> Void) {
        guard candidateId != childId else { return }
        cancel()
        candidateId = childId
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(
                nanoseconds: UInt64(FolderDragConfiguration.ejectionDelay * 1_000_000_000)
            )
            guard let self,
                  !Task.isCancelled,
                  candidateId == childId else { return }
            task = nil
            candidateId = nil
            action()
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        candidateId = nil
    }

    func endDragging() {
        cancel()
        draggedChildId = nil
    }
}

private struct FolderEjectionDropDelegate: DropDelegate {
    let panelRect: CGRect
    let coordinator: FolderEjectionCoordinator
    let onArmEjection: (String) -> Void
    let onCancelEjection: () -> Void

    func validateDrop(info: DropInfo) -> Bool {
        // The destination spans the whole folder mode. It must remain valid
        // from drag start; AppKit does not re-enter the same destination just
        // because the pointer later crosses our logical panel boundary.
        coordinator.draggedChildId != nil
    }

    func dropEntered(info: DropInfo) {
        updateEjectionState(at: info.location)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard coordinator.draggedChildId != nil else { return nil }
        updateEjectionState(at: info.location)
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        DispatchQueue.main.async {
            onCancelEjection()
            coordinator.endDragging()
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        // Releasing before the dwell completes keeps the app in the folder.
        // A successful ejection happens while the pointer is still held down,
        // allowing the same drag session to continue over the home grid.
        DispatchQueue.main.async {
            onCancelEjection()
        }
        return false
    }

    private func updateEjectionState(at location: CGPoint) {
        guard let draggedAppId = coordinator.draggedChildId else { return }
        guard !panelRect.contains(location) else {
            DispatchQueue.main.async {
                onCancelEjection()
            }
            return
        }
        DispatchQueue.main.async {
            onArmEjection(draggedAppId)
        }
    }
}

// MARK: - Panel metrics

struct FolderPanelMetrics {
    let size: CGSize
    let itemCount: Int

    var titleTop: CGFloat {
        min(max(size.height * 0.04, 30), 54)
    }

    var titlePanelSpacing: CGFloat { 16 }

    var titleWidth: CGFloat {
        min(420, max(220, size.width * 0.42))
    }

    var columnCount: Int {
        min(maxColumns, max(1, itemCount))
    }

    var maxColumns: Int {
        let availableWidth = max(itemWidth, panelWidth - horizontalPadding * 2)
        let fittingColumns = Int((availableWidth + columnSpacing) / (itemWidth + columnSpacing))
        return max(1, min(8, fittingColumns))
    }

    var panelWidth: CGFloat {
        let preferred = min(1_240, max(760, size.width * 0.72))
        return max(560, min(size.width - 120, preferred))
    }

    var panelHeight: CGFloat {
        let baseHeight = size.height * 0.25
        let contentHeight = verticalPadding * 2
            + CGFloat(rowCount) * itemHeight
            + CGFloat(max(0, rowCount - 1)) * rowSpacing
        let maximumHeight = min(520, size.height - 210)
        return max(220, min(maximumHeight, max(baseHeight, contentHeight)))
    }

    var cornerRadius: CGFloat { 28 }

    var previewSize: CGFloat {
        min(max(iconSize * 1.28, 96), 116)
    }

    var horizontalPadding: CGFloat {
        max(48, itemWidth * 0.42)
    }

    var verticalPadding: CGFloat { 34 }

    var centeredGridHeight: CGFloat {
        max(0, panelHeight - verticalPadding * 2)
    }

    var iconSize: CGFloat {
        min(max(size.width * 0.044, 80), 94)
    }

    var labelSize: CGFloat { 12 }
    var itemWidth: CGFloat { iconSize + 36 }
    var itemHeight: CGFloat { iconSize + 30 }

    var columnSpacing: CGFloat {
        max(28, min(44, itemWidth * 0.30))
    }

    var rowSpacing: CGFloat { 22 }

    var rowCount: Int {
        max(1, Int(ceil(Double(itemCount) / Double(columnCount))))
    }

    var columns: [SwiftUI.GridItem] {
        Array(
            repeating: SwiftUI.GridItem(.fixed(itemWidth), spacing: columnSpacing, alignment: .center),
            count: columnCount
        )
    }

    var panelRect: CGRect {
        let groupHeight = panelHeight + titlePanelSpacing + 30
        let groupTop = max(titleTop, (size.height - groupHeight) / 2)
        let top = groupTop + titlePanelSpacing + 30
        return CGRect(
            x: (size.width - panelWidth) / 2,
            y: top,
            width: panelWidth,
            height: panelHeight
        )
    }
}
