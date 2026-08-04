//
//  OrbitPadRootView.swift
//  OrbitPad
//
//  Root content of the panel: search bar, paged grid, dots, folder overlay.
//  Owns the gesture-driven horizontal pager with snap-to-page behavior.
//

import AppKit
import QuartzCore
import SwiftUI
import UniformTypeIdentifiers

struct OrbitPadRootView: View {
    @ObservedObject var viewModel: OrbitPadViewModel
    @StateObject private var gridDragSession = GridDragSession()
    @State private var pagerInteraction = PagerInteractionState()
    @State private var edgePagingCoordinator = GridEdgePagingCoordinator()
    @State private var dragOffset: CGFloat = 0
    @State private var pageWidth: CGFloat = 0
    @State private var pendingTrash: AppItem?
    @State private var trashError: String?
    @State private var lastItemInteractionAt: Date = .distantPast
    @State private var hoveredGridItemId: String?
    @State private var openingFolderItemId: String?
    @State private var folderHeroFrames: [UUID: CGRect] = [:]
    @State private var activeFolderSourceFrame: CGRect?
    @State private var overlayPhase: LaunchpadOverlayPhase = .preparing
    @State private var chromeVisible = false
    @State private var launchPhase: LaunchpadIconLaunchPhase = .idle
    @State private var launchingItemId: String?
    @State private var inputLocked = false
    @State private var openingLayoutLocked = true
    @State private var launchpadMode: LaunchpadMode = .home
    @State private var folderHomeHidden = false
    @State private var folderTransitionGeneration = 0
    @State private var folderTransitionActive = false
    @State private var isPaging = false
    @State private var activePageRenderSet: Set<Int>?
    @State private var searchFocused = false
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack {
                // Translucent dark veil sits above the blurred background (which
                // is rendered by the hosting NSPanel's underlying view).
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { handleBackgroundTap() }

                VStack(spacing: 0) {
                    SearchBarView(
                        text: searchTextBinding,
                        isFocused: $searchFocused,
                        onTextChanged: applySearchText
                    )
                        .opacity(chromeOpacity)
                        .padding(.top, 58)
                        .padding(.bottom, 18)
                        .animation(LaunchpadAnimation.openAnimation, value: chromeVisible)
                        .animation(LaunchpadAnimation.launchFadeAnimation, value: launchPhase)

                    contentArea(width: width)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture { handleBackgroundTap() }

                    PageDotsView(
                        count: viewModel.pages.count,
                        current: Binding(
                            get: { viewModel.currentPage },
                            set: { viewModel.selectPage($0) }
                        ),
                        onSelect: { snap(to: $0, width: width) }
                    )
                    .opacity(viewModel.searchQuery.isEmpty ? chromeOpacity : 0)
                    .padding(.bottom, 112)
                    .animation(.easeInOut(duration: 0.18), value: viewModel.searchQuery)
                    .animation(LaunchpadAnimation.openAnimation, value: chromeVisible)
                    .animation(LaunchpadAnimation.launchFadeAnimation, value: launchPhase)
                }
                .opacity(homeGridOpacity)
                .scaleEffect(homeGridScale)
                .blur(radius: homeGridBlur)
                .allowsHitTesting(launchpadMode == .home && viewModel.openFolder == nil)
            }
            .onAppear {
                searchFocused = false
                if width > 1 {
                    pageWidth = width
                }
                beginOpenAnimation()
            }
            .onChange(of: width) { _, new in
                guard new > 1 else { return }
                withTransaction(Transaction(animation: nil)) {
                    pageWidth = new
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .orbitPadFocusSearch)) { _ in
                searchFocused = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .orbitPadBlurSearch)) { _ in
                searchFocused = false
            }
            .onReceive(NotificationCenter.default.publisher(for: .orbitPadActivateSelection)) { _ in
                activateKeyboardSelection()
            }
            .onReceive(NotificationCenter.default.publisher(for: .orbitPadWillDismissPanel)) { _ in
                resetTransientStateForDismissal()
                beginCloseAnimation()
            }
            .onReceive(NotificationCenter.default.publisher(for: .orbitPadWillPresentPanel)) { _ in
                resetTransientStateForPresentation()
                searchFocused = false
                beginOpenAnimation()
            }
            .onReceive(NotificationCenter.default.publisher(for: .orbitPadEscape)) { _ in
                handleEscape()
            }
            .onChange(of: viewModel.openFolder?.id) { _, _ in
                updateMenuBarOverlayDim()
            }
            .onChange(of: pendingTrash?.id) { _, _ in
                updateMenuBarOverlayDim()
            }
        }
        // Receive Escape, arrows, etc. via NSEvent monitors in AppDelegate;
        // here we only handle search-keyboard interplay.
        .overlay {
            if let folder = viewModel.openFolder {
                FolderExpansionView(
                    viewModel: viewModel,
                    folder: folder,
                    mode: launchpadMode,
                    heroPresented: openingFolderItemId != nil,
                    sourceFrame: activeFolderSourceFrame,
                    onRequestClose: beginCloseFolder,
                    onLaunchApp: launchFolderApp,
                    onBeginAppDrag: beginFolderAppDrag,
                    onEjectApp: ejectFolderAppToHome
                )
            }
        }
        .overlay {
            if let app = pendingTrash {
                TrashConfirmationView(
                    title: settings.text(.moveToTrashTitle),
                    message: settings.format(.moveToTrashMessage, app.displayName),
                    appIcon: IconCache.shared.appIcon(for: app),
                    confirmTitle: settings.text(.moveToTrash),
                    cancelTitle: settings.text(.cancel),
                    onConfirm: {
                        do {
                            try viewModel.trash(itemId: "app:\(app.id)")
                        } catch {
                            trashError = error.localizedDescription
                        }
                        pendingTrash = nil
                    },
                    onCancel: {
                        closeTrashConfirmation()
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }
        }
        .environmentObject(IconCache.shared)
        .coordinateSpace(name: FolderHeroCoordinateSpace.name)
        .onPreferenceChange(FolderHeroFramePreferenceKey.self) { frames in
            folderHeroFrames = frames
        }
        .alert(settings.text(.unableToMoveToTrash), isPresented: Binding(
            get: { trashError != nil },
            set: { if !$0 { trashError = nil } }
        )) {
            Button(settings.text(.ok), role: .cancel) { trashError = nil }
        } message: {
            Text(trashError ?? "")
        }
        .environment(\.layoutDirection, settings.layoutDirection)
        .environment(\.locale, settings.locale)
        .preferredColorScheme(settings.colorScheme)
    }

    private var chromeOpacity: Double {
        guard chromeVisible, !launchPhase.hidesSecondaryChrome else { return 0 }
        return 1
    }

    private var homeGridOpacity: Double {
        folderHomeHidden ? 0 : 1
    }

    private var homeGridScale: CGFloat {
        // The hero source lives inside this hierarchy. Scaling its ancestor
        // while matched geometry is resolving changes the source coordinate
        // space mid-flight and produces a subtle hitch near animation start.
        1
    }

    private var homeGridBlur: CGFloat {
        0
    }

    private var searchTextBinding: Binding<String> {
        Binding(
            get: { viewModel.searchQuery },
            set: applySearchText
        )
    }

    private func applySearchText(_ newValue: String) {
        guard viewModel.searchQuery != newValue else { return }
        viewModel.searchQuery = newValue
        viewModel.updateSearch()
    }

    // MARK: - Paged content

    @ViewBuilder
    private func contentArea(width: CGFloat) -> some View {
        if !viewModel.searchQuery.isEmpty {
            // Search mode: flat grid of results, single page, no paging gesture.
            searchResultsView
        } else {
            pagedGrid(width: width)
        }
    }

    private var searchResultsView: some View {
        let columns: [SwiftUI.GridItem] = Array(
            repeating: SwiftUI.GridItem(.fixed(viewModel.geometry.cellWidth),
                                spacing: viewModel.geometry.interitemSpacing),
            count: viewModel.geometry.columns
        )
        return ScrollView {
            LazyVGrid(columns: columns, spacing: viewModel.geometry.lineSpacing) {
                ForEach(Array(viewModel.searchResults.enumerated()), id: \.element.id) { index, item in
                    AppIconView(
                        item: item,
                        geometry: viewModel.geometry,
                        isEditing: false,
                        isSelected: viewModel.selection == IndexPath(item: index, section: 0),
                        phase: 0,
                        isDropTarget: false,
                        isFolderMergeCandidate: false,
                        isFolderMergeTarget: false,
                        isOpening: openingFolderItemId == item.id,
                        launchPhase: launchPhase,
                        launchingItemId: launchingItemId,
                        onClick: { handleTap(item) },
                        onOpen: { handleTap(item) },
                        onShowInFinder: { showInFinder(item) },
                        onRemove: { remove(item) },
                        onDeleteRequest: { requestTrash(item) },
                        onBeginEditing: { viewModel.isEditing = true },
                        onPointerDown: markItemInteraction,
                        onContext: { _ in }
                    )
                }
            }
            .padding(.horizontal, viewModel.geometry.horizontalInset)
            .padding(.vertical, 18)
        }
        .contentShape(Rectangle())
        .onTapGesture { handleBackgroundTap() }
    }

    private func pagedGrid(width: CGFloat) -> some View {
        let stableWidth = width > 1 ? width : max(pageWidth, 1)
        let baseOffset = -CGFloat(viewModel.currentPage) * stableWidth
        let total = baseOffset + dragOffset

        return ZStack {
            HStack(spacing: 0) {
                ForEach(Array(viewModel.pages.enumerated()), id: \.element.id) { index, page in
                    if shouldRenderPage(index) {
                        PageGridView(
                            dragSession: gridDragSession,
                            page: page,
                            geometry: viewModel.geometry,
                            language: settings.effectiveLanguage,
                            isEditing: viewModel.isEditing,
                            selection: viewModel.selection,
                            section: index,
                            openingItemId: openingFolderItemId,
                            launchPhase: launchPhase,
                            launchingItemId: launchingItemId,
                            onItemTap: { handleTap($0) },
                            onItemOpen: { handleTap($0) },
                            onItemShowInFinder: showInFinder,
                            onItemRemove: remove,
                            onItemDeleteRequest: requestTrash,
                            onBeginEditing: { viewModel.isEditing = true },
                            onItemPointerDown: markItemInteraction,
                            onItemHoverChange: { itemId, isInside in
                                if isInside {
                                    hoveredGridItemId = itemId
                                } else if hoveredGridItemId == itemId {
                                    hoveredGridItemId = nil
                                }
                            },
                            onItemContext: handleContext,
                            onDragStarted: { itemId in
                                viewModel.beginReorderPreview(itemId: itemId)
                            },
                            onReorderPreview: { droppedId, targetId in
                                viewModel.previewReorder(droppedId: droppedId, targetId: targetId)
                            },
                            onDragCancelled: {
                                viewModel.cancelReorderPreview()
                            },
                            onItemDragDrop: handleGridDrop,
                            onPageDragDrop: handleGridPageDrop
                        )
                        .equatable()
                        .frame(width: stableWidth)
                        .allowsHitTesting(!isPaging && index == viewModel.currentPage)
                    } else {
                        Color.clear
                            .frame(width: stableWidth)
                    }
                }
            }
            .frame(width: stableWidth * CGFloat(max(viewModel.pages.count, 1)), alignment: .leading)
            .offset(x: total)
            .transaction { transaction in
                if openingLayoutLocked || overlayPhase == .preparing {
                    transaction.animation = nil
                }
            }

            HorizontalPagerEventView(
                onScroll: { delta in
                    handleHorizontalScroll(delta: delta, width: stableWidth)
                },
                onScrollEnded: { releaseDelta in
                    finishHorizontalScroll(width: stableWidth, releaseDelta: releaseDelta)
                }
            )
            .allowsHitTesting(false)

            if gridDragSession.isDragging {
                GridEdgePagingOverlay(
                    currentPage: viewModel.currentPage,
                    pageCount: viewModel.pages.count,
                    coordinator: edgePagingCoordinator,
                    onRequestPage: { direction in
                        turnPageDuringGridDrag(direction, width: stableWidth)
                    }
                )
                .zIndex(20)
            }
        }
            .frame(width: stableWidth, alignment: .leading)
            .contentShape(Rectangle())
            .clipped()
            .simultaneousGesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { value in
                        guard viewModel.searchQuery.isEmpty, viewModel.openFolder == nil else { return }
                        guard hoveredGridItemId == nil, !gridDragSession.isDragging else { return }
                        guard abs(value.translation.width) > abs(value.translation.height) else { return }
                        beginPagingIfNeeded()
                        withTransaction(Transaction(animation: nil)) {
                            dragOffset = rubberBandedOffset(value.translation.width)
                        }
                    }
                    .onEnded { value in
                        guard hoveredGridItemId == nil, !gridDragSession.isDragging else {
                            withTransaction(Transaction(animation: nil)) {
                                dragOffset = 0
                            }
                            return
                        }
                        finishDrag(translation: value.translation.width,
                                   predicted: value.predictedEndTranslation.width,
                                   width: stableWidth)
                    }
            )
            .onChange(of: viewModel.pages.count) { _, _ in
                if openingLayoutLocked {
                    dragOffset = 0
                } else if overlayPhase == .open {
                    withAnimation(.easeOut(duration: 0.2)) { dragOffset = 0 }
                } else {
                    dragOffset = 0
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .orbitPadPageLeft)) { _ in
                requestKeyboardPage(step: -1, width: width)
            }
            .onReceive(NotificationCenter.default.publisher(for: .orbitPadPageRight)) { _ in
                requestKeyboardPage(step: 1, width: width)
            }
    }

    // MARK: - Helpers

    private func shouldRenderPage(_ index: Int) -> Bool {
        if let activePageRenderSet {
            return activePageRenderSet.contains(index)
        }
        return abs(index - viewModel.currentPage) <= 1
    }

    private func interactivePageRenderSet(around page: Int) -> Set<Int> {
        let last = max(0, viewModel.pages.count - 1)
        return Set((page - 1...page + 1).filter { $0 >= 0 && $0 <= last })
    }

    private func beginPagingIfNeeded() {
        guard !isPaging else { return }
        isPaging = true
        activePageRenderSet = interactivePageRenderSet(around: viewModel.currentPage)
        IconCache.shared.preloadAsync(
            items: viewModel.pageItems(around: viewModel.currentPage)
        )
    }

    private func rubberBandedOffset(_ offset: CGFloat) -> CGFloat {
        if viewModel.currentPage == 0, offset > 0 {
            return offset * 0.28
        }
        if viewModel.currentPage >= viewModel.pages.count - 1, offset < 0 {
            return offset * 0.28
        }
        return offset
    }

    private func handleHorizontalScroll(delta: CGFloat, width: CGFloat) {
        guard !openingLayoutLocked,
              viewModel.searchQuery.isEmpty,
              viewModel.openFolder == nil,
              abs(delta) > 0.05 else { return }

        beginPagingIfNeeded()
        pagerInteraction.horizontalScrollAccumulator += delta
        let maxOffset = max(width, 180)
        pagerInteraction.horizontalScrollAccumulator = min(
            max(pagerInteraction.horizontalScrollAccumulator, -maxOffset),
            maxOffset
        )

        withTransaction(Transaction(animation: nil)) {
            dragOffset = rubberBandedOffset(pagerInteraction.horizontalScrollAccumulator)
        }
    }

    private func finishHorizontalScroll(width: CGFloat, releaseDelta: CGFloat) {
        let offset = pagerInteraction.horizontalScrollAccumulator
        pagerInteraction.horizontalScrollAccumulator = 0
        let threshold = width * 0.3
        // Precise trackpads and Magic Mouse report a small point delta per
        // sample. A fast flick is represented by its peak sample, not by the
        // almost-zero final sample emitted as the fingers leave the surface.
        let flickThreshold = width * 0.0015
        var next = viewModel.currentPage
        var usesFlickSnap = false
        if offset <= -threshold || releaseDelta <= -flickThreshold {
            next = min(viewModel.currentPage + 1, viewModel.pages.count - 1)
            usesFlickSnap = abs(offset) < threshold
        } else if offset >= threshold || releaseDelta >= flickThreshold {
            next = max(viewModel.currentPage - 1, 0)
            usesFlickSnap = abs(offset) < threshold
        }
        snap(
            to: next,
            width: width,
            animation: usesFlickSnap ? flickPageAnimation : pageSnapAnimation,
            duration: usesFlickSnap ? 0.26 : 0.30
        )
    }

    private func finishDrag(translation: CGFloat, predicted: CGFloat, width: CGFloat) {
        let distanceThreshold = width * 0.22
        let minimumFlickDistance: CGFloat = 24
        let projectedThreshold = width * 0.10
        var next = viewModel.currentPage
        var usesFlickSnap = false

        let flicksLeft = translation <= -minimumFlickDistance
            && predicted <= -projectedThreshold
        let flicksRight = translation >= minimumFlickDistance
            && predicted >= projectedThreshold

        if translation <= -distanceThreshold || flicksLeft {
            next = min(viewModel.currentPage + 1, viewModel.pages.count - 1)
            usesFlickSnap = abs(translation) < distanceThreshold
        } else if translation >= distanceThreshold || flicksRight {
            next = max(viewModel.currentPage - 1, 0)
            usesFlickSnap = abs(translation) < distanceThreshold
        }
        snap(
            to: next,
            width: width,
            animation: usesFlickSnap ? flickPageAnimation : pageSnapAnimation,
            duration: usesFlickSnap ? 0.26 : 0.30
        )
    }

    private var pageSnapAnimation: Animation {
        .timingCurve(0.20, 0.84, 0.22, 1, duration: 0.30)
    }

    private var flickPageAnimation: Animation {
        .timingCurve(0.18, 0.88, 0.20, 1, duration: 0.26)
    }

    private var dragEdgePageAnimation: Animation {
        .timingCurve(0.20, 0.84, 0.22, 1, duration: 0.24)
    }

    private func requestKeyboardPage(step: Int, width: CGFloat) {
        guard !openingLayoutLocked,
              viewModel.searchQuery.isEmpty,
              viewModel.openFolder == nil,
              !viewModel.pages.isEmpty else { return }

        let source = viewModel.currentPage
        let base = pagerInteraction.keyboardTargetPage ?? source
        let destination = OrbitPadViewModel.keyboardPageTarget(
            currentPage: source,
            pendingTarget: pagerInteraction.keyboardTargetPage,
            pageCount: viewModel.pages.count,
            step: step
        )
        guard destination != base else { return }

        pagerInteraction.keyboardTargetPage = destination
        let lowerBound = max(0, min(source, destination) - 1)
        let upperBound = min(viewModel.pages.count - 1, max(source, destination) + 1)
        activePageRenderSet = Set(lowerBound...upperBound)
        IconCache.shared.preloadAsync(
            items: viewModel.pageItems(
                around: source,
                radius: abs(destination - source) + 1
            )
        )
        snap(to: destination, width: width)
    }

    private func turnPageDuringGridDrag(_ direction: GridEdgeDirection, width: CGFloat) {
        guard gridDragSession.isDragging, !isPaging else { return }
        let destination: Int
        switch direction {
        case .left:
            destination = viewModel.currentPage - 1
        case .right:
            destination = viewModel.currentPage + 1
        }
        guard viewModel.pages.indices.contains(destination) else { return }

        gridDragSession.prepareForPageTransition()
        snap(
            to: destination,
            width: width,
            animation: dragEdgePageAnimation,
            duration: 0.24
        )
    }

    private func snap(
        to index: Int,
        width: CGFloat,
        animation: Animation? = nil,
        duration: TimeInterval = 0.30
    ) {
        let source = viewModel.currentPage
        let destination = min(max(0, index), max(0, viewModel.pages.count - 1))
        let targetOffset = -CGFloat(destination - source) * width
        let selectedAnimation = animation ?? pageSnapAnimation
        isPaging = true
        if activePageRenderSet == nil {
            activePageRenderSet = interactivePageRenderSet(around: source)
        }
        IconCache.shared.preloadAsync(items: viewModel.pageItems(around: destination))

        withAnimation(selectedAnimation) {
            dragOffset = targetOffset
        }
        schedulePagingReset(source: source, destination: destination, duration: duration)
    }

    private func schedulePagingReset(source: Int, destination: Int, duration: TimeInterval) {
        pagerInteraction.pagingResetTask?.cancel()
        pagerInteraction.pagingResetTask = Task {
            try? await Task.sleep(nanoseconds: UInt64((duration + 0.02) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withTransaction(Transaction(animation: nil)) {
                    if viewModel.currentPage == source {
                        viewModel.selectPage(destination)
                    }
                    dragOffset = 0
                }
                isPaging = false
                activePageRenderSet = nil
                pagerInteraction.keyboardTargetPage = nil
            }
        }
    }

    private func beginOpenAnimation() {
        overlayPhase = .preparing
        openingLayoutLocked = true
        chromeVisible = false
        launchPhase = .idle
        launchingItemId = nil
        inputLocked = false

        DispatchQueue.main.async {
            withAnimation(LaunchpadAnimation.openAnimation) {
                overlayPhase = .open
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + LaunchpadAnimation.chromeDelay) {
            guard launchPhase == .idle else { return }
            withAnimation(LaunchpadAnimation.openAnimation) {
                chromeVisible = true
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + LaunchpadAnimation.openDuration + 0.08) {
            guard overlayPhase == .open, launchPhase == .idle else { return }
            openingLayoutLocked = false
        }
    }

    private func beginCloseAnimation() {
        guard overlayPhase != .closing else { return }
        withAnimation(LaunchpadAnimation.closeAnimation) {
            overlayPhase = .closing
            chromeVisible = false
        }
    }

    private func handleTap(_ item: GridItem) {
        markItemInteraction()
        guard !inputLocked else { return }

        switch item {
        case .app(let app):
            launch(app: app, itemId: item.id)
        case .folder(let folder):
            beginOpenFolder(folder, itemId: item.id)
        }
    }

    private func activateKeyboardSelection() {
        guard let item = viewModel.selectedItem else { return }
        searchFocused = false
        handleTap(item)
    }

    private func beginOpenFolder(_ folder: FolderItem, itemId: String) {
        guard launchPhase == .idle else { return }
        guard case .home = launchpadMode else { return }
        guard !folderTransitionActive else { return }

        folderTransitionGeneration += 1
        let generation = folderTransitionGeneration
        folderTransitionActive = true
        activeFolderSourceFrame = folderHeroFrames[folder.id]
        searchFocused = false
        withAnimation(FolderModeAnimation.heroOpen) {
            openingFolderItemId = itemId
            launchpadMode = .openingFolder(folder.id)
            viewModel.openFolderItem(folder)
        }
        withAnimation(FolderModeAnimation.homeExit) {
            folderHomeHidden = true
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + FolderModeAnimation.openTotalDuration) {
            guard generation == folderTransitionGeneration else { return }
            launchpadMode = .folder(folder.id)
            folderTransitionActive = false
        }

        scheduleFolderTransitionWatchdog(
            generation: generation,
            delay: FolderModeAnimation.openTotalDuration + 0.35
        ) {
            guard viewModel.openFolder?.id == folder.id,
                  folderTransitionActive || launchpadMode == .openingFolder(folder.id) else { return }
            launchpadMode = .folder(folder.id)
            folderTransitionActive = false
        }
    }

    private func beginCloseFolder() {
        guard let folder = viewModel.openFolder else { return }
        guard !isClosingFolderMode else { return }

        folderTransitionGeneration += 1
        let generation = folderTransitionGeneration
        folderTransitionActive = true
        withAnimation(FolderModeAnimation.detailsClose) {
            launchpadMode = .closingFolder(folder.id)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + FolderModeAnimation.closeContentLead) {
            guard generation == folderTransitionGeneration else { return }
            withAnimation(FolderModeAnimation.homeRestore) {
                folderHomeHidden = false
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + FolderModeAnimation.closeTotalDuration) {
            guard generation == folderTransitionGeneration else { return }
            forceCloseFolderState()
        }

        scheduleFolderTransitionWatchdog(
            generation: generation,
            delay: FolderModeAnimation.closeTotalDuration + 0.35
        ) {
            guard viewModel.openFolder != nil || launchpadMode != .home || folderHomeHidden || folderTransitionActive else { return }
            forceCloseFolderState()
        }
    }

    private var isClosingFolderMode: Bool {
        if case .closingFolder = launchpadMode { return true }
        return false
    }

    private func scheduleFolderTransitionWatchdog(
        generation: Int,
        delay: TimeInterval,
        recovery: @escaping () -> Void
    ) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard generation == folderTransitionGeneration else { return }
            recovery()
        }
    }

    private func forceCloseFolderState() {
        viewModel.closeFolder()
        launchpadMode = .home
        folderHomeHidden = false
        folderTransitionActive = false
        openingFolderItemId = nil
        activeFolderSourceFrame = nil
        postMenuBarOverlayAlpha(LaunchpadBackdrop.baseVeilAlpha, duration: 0.08)
    }

    private func launchFolderApp(_ app: AppItem) {
        guard viewModel.openFolder != nil else { return }
        folderTransitionGeneration += 1
        launchpadMode = .closingFolder(viewModel.openFolder?.id ?? UUID())
        folderTransitionActive = true

        DispatchQueue.main.asyncAfter(deadline: .now() + FolderModeAnimation.folderLaunchDelay) {
            viewModel.launch(app)
            folderTransitionActive = false
            dismissPanel(restorePreviousApplicationFocus: false)
        }
    }

    private func beginFolderAppDrag(_ app: AppItem) {
        let item = GridItem.app(app)
        gridDragSession.beginDragging(
            item,
            onCancel: { viewModel.cancelReorderPreview() },
            onFallbackDrop: handleGridDrop,
            onFallbackPageDrop: handleGridPageDrop
        )
    }

    private func handleGridDrop(
        droppedId: String,
        target: GridItem,
        action: GridDropAction
    ) {
        viewModel.selection = nil
        switch action {
        case .reorder:
            viewModel.completeReorder(droppedId: droppedId, targetId: target.id)
        case .mergeIntoFolder:
            viewModel.completeFolderDrop(droppedId: droppedId, targetId: target.id)
        }
    }

    private func handleGridPageDrop(droppedId: String, pageIndex: Int) {
        viewModel.selection = nil
        _ = viewModel.completeMoveToPage(
            droppedId: droppedId,
            destinationPage: pageIndex
        )
    }

    /// Promote a folder child into the current page while preserving the native
    /// drag session. Once the overlay is gone, the same drag can continue over
    /// the home grid and use its normal slot-reordering drop delegates.
    private func ejectFolderAppToHome(_ app: AppItem) {
        guard let folder = viewModel.openFolder,
              gridDragSession.isDragging,
              viewModel.ejectFromFolder(
                folderId: folder.id,
                childId: app.id,
                destinationPage: viewModel.currentPage
              ) else { return }

        folderTransitionGeneration += 1
        folderTransitionActive = false
        viewModel.beginReorderPreview(itemId: GridItem.app(app).id)

        withAnimation(.timingCurve(0.20, 0.82, 0.24, 1.00, duration: 0.18)) {
            openingFolderItemId = nil
            folderHomeHidden = false
            launchpadMode = .home
            viewModel.closeFolder()
        }
    }

    private func launch(app: AppItem, itemId: String) {
        viewModel.selection = nil
        inputLocked = true
        launchingItemId = itemId

        withAnimation(LaunchpadAnimation.launchPressAnimation) {
            launchPhase = .pressing
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + LaunchpadAnimation.launchPressDuration) {
            guard launchingItemId == itemId else { return }
            withAnimation(LaunchpadAnimation.launchPressAnimation) {
                launchPhase = .released
                chromeVisible = false
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + LaunchpadAnimation.launchDismissDelay) {
            guard launchingItemId == itemId else { return }
            withAnimation(LaunchpadAnimation.launchFadeAnimation) {
                overlayPhase = .launching
                launchPhase = .fading
            }
            viewModel.launch(app)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + LaunchpadAnimation.launchDismissDelay) {
            guard launchingItemId == itemId else { return }
            dismissPanel(restorePreviousApplicationFocus: false)
        }
    }

    private func handleContext(_ item: GridItem, point: NSPoint) {
        NotificationCenter.default.post(
            name: .orbitPadContextItem,
            object: nil,
            userInfo: ["item": item, "point": NSValue(point: point)]
        )
    }

    private func showInFinder(_ item: GridItem) {
        markItemInteraction()
        guard let app = item.app else { return }
        LauncherService.showInFinder(app.bundleURL)
    }

    private func remove(_ item: GridItem) {
        markItemInteraction()
        viewModel.hideFromGrid(itemId: item.id)
    }

    private func requestTrash(_ item: GridItem) {
        markItemInteraction()
        guard let app = item.app, !app.isSystemApp else { return }
        withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.18)) {
            pendingTrash = app
        }
    }

    private func handleEscape() {
        if pendingTrash != nil {
            closeTrashConfirmation()
            return
        }

        if trashError != nil {
            trashError = nil
            return
        }

        if !viewModel.searchQuery.isEmpty {
            viewModel.searchQuery = ""
            viewModel.updateSearch()
            return
        }

        if viewModel.openFolder != nil {
            if isClosingFolderMode {
                forceCloseFolderState()
            } else {
                beginCloseFolder()
            }
        } else if viewModel.isEditing {
            viewModel.isEditing = false
        } else {
            dismissPanel()
        }
    }

    private func closeTrashConfirmation() {
        withAnimation(.easeOut(duration: 0.14)) {
            pendingTrash = nil
        }
    }

    private func resetTransientStateForDismissal() {
        settleGridDragBeforeReset()
        pendingTrash = nil
        trashError = nil
        viewModel.selection = nil
        viewModel.isEditing = false
        folderTransitionGeneration += 1
        forceCloseFolderState()
        inputLocked = false
        isPaging = false
        activePageRenderSet = nil
        dragOffset = 0
        pagerInteraction.horizontalScrollAccumulator = 0
        pagerInteraction.keyboardTargetPage = nil
        pagerInteraction.pagingResetTask?.cancel()
        postMenuBarOverlayAlpha(LaunchpadBackdrop.baseVeilAlpha, duration: 0)
    }

    private func resetTransientStateForPresentation() {
        settleGridDragBeforeReset()
        pendingTrash = nil
        trashError = nil
        folderTransitionGeneration += 1
        forceCloseFolderState()
        inputLocked = false
        launchPhase = .idle
        launchingItemId = nil
        isPaging = false
        activePageRenderSet = nil
        dragOffset = 0
        pagerInteraction.horizontalScrollAccumulator = 0
        pagerInteraction.keyboardTargetPage = nil
        pagerInteraction.pagingResetTask?.cancel()
    }

    private func updateMenuBarOverlayDim() {
        if pendingTrash != nil {
            postMenuBarOverlayAlpha(
                LaunchpadBackdrop.menuBarVeilAlpha(
                    extraOverlayAlpha: LaunchpadBackdrop.trashOverlayAlpha
                ),
                duration: 0
            )
        } else {
            postMenuBarOverlayAlpha(LaunchpadBackdrop.baseVeilAlpha, duration: 0)
        }
    }

    private func postMenuBarOverlayAlpha(_ alpha: CGFloat, duration: TimeInterval = 0.16) {
        NotificationCenter.default.post(
            name: .orbitPadMenuBarOverlayDimChanged,
            object: nil,
            userInfo: [
                "alpha": alpha,
                "duration": duration
            ]
        )
    }

    private func dismissPanel(restorePreviousApplicationFocus: Bool = true) {
        NotificationCenter.default.post(
            name: .orbitPadDismissPanel,
            object: nil,
            userInfo: ["restorePreviousApplicationFocus": restorePreviousApplicationFocus]
        )
    }

    private func handleBackgroundTap() {
        guard Date().timeIntervalSince(lastItemInteractionAt) > 0.2 else { return }
        // A drag release over an empty part of the grid can also be recognized
        // as a background tap. Commit the live slot preview and consume that
        // tap instead of dismissing OrbitPad and rolling the transaction back.
        if gridDragSession.isDragging {
            settleGridDragBeforeReset()
            return
        }
        if viewModel.openFolder != nil {
            if folderTransitionActive || isClosingFolderMode {
                forceCloseFolderState()
            } else {
                beginCloseFolder()
            }
        } else if viewModel.isEditing {
            viewModel.isEditing = false
        } else {
            dismissPanel()
        }
    }

    private func markItemInteraction() {
        lastItemInteractionAt = Date()
    }

    private func settleGridDragBeforeReset() {
        edgePagingCoordinator.cancel()
        if !gridDragSession.commitLastValidDropIfPossible() {
            gridDragSession.finish()
        }
    }
}

private enum GridEdgeDirection: Hashable {
    case left
    case right
}

private enum GridEdgePagingConfiguration {
    static let dwellDuration: TimeInterval = 0.50
    static let zoneWidthRatio: CGFloat = 0.045
}

private final class GridEdgePagingCoordinator {
    private var workItem: DispatchWorkItem?
    private var candidate: Candidate?

    func arm(
        direction: GridEdgeDirection,
        currentPage: Int,
        pageCount: Int,
        action: @escaping (GridEdgeDirection) -> Void
    ) {
        let destination = direction == .left ? currentPage - 1 : currentPage + 1
        guard destination >= 0, destination < pageCount else {
            cancel(direction: direction)
            return
        }

        let next = Candidate(direction: direction, sourcePage: currentPage)
        guard candidate != next else { return }
        cancel()
        candidate = next
        let item = DispatchWorkItem { [weak self] in
            guard let self, candidate == next else { return }
            workItem = nil
            candidate = nil
            action(direction)
        }
        workItem = item
        DispatchQueue.main.asyncAfter(
            deadline: .now() + GridEdgePagingConfiguration.dwellDuration,
            execute: item
        )
    }

    func cancel(direction: GridEdgeDirection? = nil) {
        if let direction, candidate?.direction != direction { return }
        workItem?.cancel()
        workItem = nil
        candidate = nil
    }

    private struct Candidate: Equatable {
        let direction: GridEdgeDirection
        let sourcePage: Int
    }
}

private struct GridEdgePagingOverlay: View {
    let currentPage: Int
    let pageCount: Int
    let coordinator: GridEdgePagingCoordinator
    let onRequestPage: (GridEdgeDirection) -> Void

    var body: some View {
        GeometryReader { proxy in
            let zoneWidth = proxy.size.width * GridEdgePagingConfiguration.zoneWidthRatio
            HStack(spacing: 0) {
                edgeZone(.left)
                    .frame(width: zoneWidth)
                Spacer(minLength: 0)
                edgeZone(.right)
                    .frame(width: zoneWidth)
            }
        }
        .onDisappear {
            coordinator.cancel()
        }
    }

    private func edgeZone(_ direction: GridEdgeDirection) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .onDrop(
                of: [.plainText],
                delegate: GridEdgePagingDropDelegate(
                    direction: direction,
                    currentPage: currentPage,
                    pageCount: pageCount,
                    coordinator: coordinator,
                    onRequestPage: onRequestPage
                )
            )
    }
}

private struct GridEdgePagingDropDelegate: DropDelegate {
    let direction: GridEdgeDirection
    let currentPage: Int
    let pageCount: Int
    let coordinator: GridEdgePagingCoordinator
    let onRequestPage: (GridEdgeDirection) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        switch direction {
        case .left: return currentPage > 0
        case .right: return currentPage + 1 < pageCount
        }
    }

    func dropEntered(info: DropInfo) {
        arm()
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard validateDrop(info: info) else { return nil }
        arm()
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        coordinator.cancel(direction: direction)
    }

    func performDrop(info: DropInfo) -> Bool {
        coordinator.cancel(direction: direction)
        return false
    }

    private func arm() {
        coordinator.arm(
            direction: direction,
            currentPage: currentPage,
            pageCount: pageCount,
            action: onRequestPage
        )
    }
}

private final class PagerInteractionState {
    var horizontalScrollAccumulator: CGFloat = 0
    var keyboardTargetPage: Int?
    var pagingResetTask: Task<Void, Never>?

    deinit {
        pagingResetTask?.cancel()
    }
}

private struct HorizontalPagerEventView: NSViewRepresentable {
    let onScroll: (CGFloat) -> Void
    let onScrollEnded: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onScroll: onScroll, onScrollEnded: onScrollEnded)
    }

    func makeNSView(context: Context) -> EventView {
        let view = EventView()
        view.coordinator = context.coordinator
        context.coordinator.view = view
        context.coordinator.installMonitor()
        return view
    }

    func updateNSView(_ nsView: EventView, context: Context) {
        context.coordinator.onScroll = onScroll
        context.coordinator.onScrollEnded = onScrollEnded
        context.coordinator.view = nsView
    }

    static func dismantleNSView(_ nsView: EventView, coordinator: Coordinator) {
        coordinator.removeMonitor()
    }

    final class EventView: NSView {
        weak var coordinator: Coordinator?

        override var acceptsFirstResponder: Bool { false }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            coordinator?.configureDisplayLink(for: window)
        }
    }

    final class Coordinator: NSObject {
        var onScroll: (CGFloat) -> Void
        var onScrollEnded: (CGFloat) -> Void
        weak var view: EventView?
        private var monitor: Any?
        private var displayLink: CADisplayLink?
        private var isTrackingHorizontalScroll = false
        private var lastScrollDelta: CGFloat = 0
        private var peakScrollDelta: CGFloat = 0
        private var pendingScrollDelta: CGFloat = 0

        init(onScroll: @escaping (CGFloat) -> Void, onScrollEnded: @escaping (CGFloat) -> Void) {
            self.onScroll = onScroll
            self.onScrollEnded = onScrollEnded
            super.init()
        }

        func installMonitor() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .swipe]) { [weak self] event in
                guard let self, self.handles(event) else { return event }
                return nil
            }
        }

        func removeMonitor() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
            displayLink?.invalidate()
            displayLink = nil
            pendingScrollDelta = 0
            peakScrollDelta = 0
        }

        func configureDisplayLink(for window: NSWindow?) {
            displayLink?.invalidate()
            displayLink = nil
            guard let window else { return }

            let link = window.displayLink(target: self, selector: #selector(displayLinkFired(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
            link.add(to: .main, forMode: .common)
            displayLink = link
        }

        @objc private func displayLinkFired(_ link: CADisplayLink) {
            flushPendingScroll()
        }

        private func enqueueScroll(_ delta: CGFloat) {
            pendingScrollDelta += delta
            if displayLink == nil {
                flushPendingScroll()
            }
        }

        private func flushPendingScroll() {
            guard abs(pendingScrollDelta) > 0.001 else { return }
            let delta = pendingScrollDelta
            pendingScrollDelta = 0
            onScroll(delta)
        }

        private func handles(_ event: NSEvent) -> Bool {
            guard let view,
                  let window = view.window,
                  window.isVisible,
                  event.window === window else {
                return false
            }

            let localPoint = view.convert(event.locationInWindow, from: nil)
            guard view.bounds.contains(localPoint) else { return false }

            switch event.type {
            case .scrollWheel:
                if !event.momentumPhase.isEmpty {
                    if isTrackingHorizontalScroll,
                       event.momentumPhase == .began || event.momentumPhase == .ended || event.momentumPhase == .cancelled {
                        flushPendingScroll()
                        recordScrollDelta(event.scrollingDeltaX)
                        let releaseDelta = resolvedReleaseDelta()
                        isTrackingHorizontalScroll = false
                        lastScrollDelta = 0
                        peakScrollDelta = 0
                        onScrollEnded(releaseDelta)
                        return true
                    }
                    return isTrackingHorizontalScroll
                }

                if event.phase == .ended || event.phase == .cancelled {
                    guard isTrackingHorizontalScroll else { return false }
                    flushPendingScroll()
                    let releaseDelta = resolvedReleaseDelta()
                    isTrackingHorizontalScroll = false
                    lastScrollDelta = 0
                    peakScrollDelta = 0
                    onScrollEnded(releaseDelta)
                    return true
                }

                let x = abs(event.scrollingDeltaX)
                let y = abs(event.scrollingDeltaY)
                guard x > 0.05, x >= y * 0.35 else { return false }
                isTrackingHorizontalScroll = true
                recordScrollDelta(event.scrollingDeltaX)
                enqueueScroll(event.scrollingDeltaX)
                return true

            case .swipe:
                let x = abs(event.deltaX)
                let y = abs(event.deltaY)
                guard x > 0.05, x >= y * 0.35 else { return false }
                let delta = event.deltaX * max(view.bounds.width * 0.12, 1)
                enqueueScroll(delta)
                flushPendingScroll()
                onScrollEnded(delta)
                return true

            default:
                return false
            }
        }

        private func recordScrollDelta(_ delta: CGFloat) {
            guard abs(delta) > 0.001 else { return }
            if lastScrollDelta != 0, delta.sign != lastScrollDelta.sign {
                peakScrollDelta = delta
            } else if abs(delta) > abs(peakScrollDelta) {
                peakScrollDelta = delta
            }
            lastScrollDelta = delta
        }

        private func resolvedReleaseDelta() -> CGFloat {
            abs(peakScrollDelta) >= abs(lastScrollDelta) ? peakScrollDelta : lastScrollDelta
        }
    }
}

private struct TrashConfirmationView: View {
    let title: String
    let message: String
    let appIcon: NSImage
    let confirmTitle: String
    let cancelTitle: String
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(Double(LaunchpadBackdrop.trashOverlayAlpha))
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onCancel)

            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 18) {
                    ZStack(alignment: .bottomTrailing) {
                        Image(nsImage: appIcon)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 62, height: 62)
                            .shadow(color: .black.opacity(0.22), radius: 8, y: 4)

                        ZStack {
                            Circle()
                                .fill(Color(red: 0.90, green: 0.16, blue: 0.13))
                            Image(systemName: "trash.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                        }
                        .frame(width: 23, height: 23)
                        .offset(x: 4, y: 4)
                        .shadow(color: .black.opacity(0.22), radius: 3, y: 1)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text(title)
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.97))
                            .shadow(color: .black.opacity(0.30), radius: 1, y: 1)

                        Text(message)
                            .font(.system(size: 14))
                            .foregroundStyle(.white.opacity(0.80))
                            .shadow(color: .black.opacity(0.26), radius: 1, y: 1)
                            .fixedSize(horizontal: false, vertical: true)
                            .lineSpacing(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.bottom, 24)

                Rectangle()
                    .fill(.white.opacity(0.12))
                    .frame(height: 1)
                    .padding(.horizontal, -26)

                HStack(spacing: 12) {
                    Spacer()

                    dialogButton(title: cancelTitle, role: .cancel, action: onCancel)
                        .keyboardShortcut(.cancelAction)

                    dialogButton(title: confirmTitle, role: .destructive, action: onConfirm)
                        .keyboardShortcut(.defaultAction)
                }
                .padding(.top, 18)
            }
            .padding(.horizontal, 26)
            .padding(.top, 26)
            .padding(.bottom, 22)
            .frame(width: 470)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(.white.opacity(0.20), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.42), radius: 40, y: 22)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .onTapGesture {}
        }
    }

    @ViewBuilder
    private func dialogButton(title: String, role: DialogButtonRole, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(role == .destructive ? .white : .white.opacity(0.94))
                .shadow(color: .black.opacity(0.22), radius: 0.8, y: 0.5)
                .frame(minWidth: 108)
                .frame(height: 36)
                .background(buttonBackground(for: role), in: Capsule())
                .overlay {
                    if role == .cancel {
                        Capsule()
                            .strokeBorder(.white.opacity(0.22), lineWidth: 1)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    private func buttonBackground(for role: DialogButtonRole) -> Color {
        switch role {
        case .cancel:
            return Color.white.opacity(0.13)
        case .destructive:
            return Color(red: 0.90, green: 0.16, blue: 0.13)
        }
    }

    private enum DialogButtonRole {
        case cancel
        case destructive
    }
}

extension Notification.Name {
    static let orbitPadDismissPanel = Notification.Name("orbitPadDismissPanel")
    static let orbitPadWillPresentPanel = Notification.Name("orbitPadWillPresentPanel")
    static let orbitPadWillDismissPanel = Notification.Name("orbitPadWillDismissPanel")
    static let orbitPadContextItem = Notification.Name("orbitPadContextItem")
    static let orbitPadPageLeft = Notification.Name("orbitPadPageLeft")
    static let orbitPadPageRight = Notification.Name("orbitPadPageRight")
    static let orbitPadHorizontalScrollChanged = Notification.Name("orbitPadHorizontalScrollChanged")
    static let orbitPadHorizontalScrollEnded = Notification.Name("orbitPadHorizontalScrollEnded")
    static let orbitPadEscape = Notification.Name("orbitPadEscape")
    static let orbitPadFocusSearch = Notification.Name("orbitPadFocusSearch")
    static let orbitPadBlurSearch = Notification.Name("orbitPadBlurSearch")
    static let orbitPadActivateSelection = Notification.Name("orbitPadActivateSelection")
    static let orbitPadMoveFolderSelection = Notification.Name("orbitPadMoveFolderSelection")
    static let orbitPadActivateFolderSelection = Notification.Name("orbitPadActivateFolderSelection")
    static let orbitPadOpenPanel = Notification.Name("orbitPadOpenPanel")
    static let orbitPadCloseFolderAnimated = Notification.Name("orbitPadCloseFolderAnimated")
    static let orbitPadMenuBarOverlayDimChanged = Notification.Name("orbitPadMenuBarOverlayDimChanged")
}
