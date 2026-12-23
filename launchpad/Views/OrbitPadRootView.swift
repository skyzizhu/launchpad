import SwiftUI

/// Owns the lifetime of launcher state. Feature extensions compose the grid,
/// handle pointer input and perform actions without creating extra windows.
struct OrbitPadRootView: View {
    @ObservedObject var viewModel: OrbitPadViewModel
    @EnvironmentObject var settings: AppSettings
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    private let onOpenSettings: () -> Void

    @State private(set) var homeScroll = GridScrollState()
    @State private(set) var folderScroll = GridScrollState()
    @State private(set) var gridDragSession = GridDragSession()
    @State private(set) var pagerInteraction = PagerInteractionState()
    @State private(set) var folders = FolderPresentation()
    @State private(set) var actions = LauncherItemState()
    @State private(set) var panelHeight: CGFloat = 0
    @State private(set) var pageWidth: CGFloat = 0
    @State private(set) var isPresented = false
    @GestureState var pointerActive = false
    @FocusState private var searchFocused: Bool

    init(viewModel: OrbitPadViewModel, onOpenSettings: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onOpenSettings = onOpenSettings
    }

    var vertical: Bool { settings.scrollDirection == .vertical }

    func clearSearchFocus() { searchFocused = false }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            home(in: proxy.size)
                .onAppear {
                    searchFocused = false
                    panelHeight = proxy.size.height
                    if width > 1 {
                        pageWidth = width
                    }
                    isPresented = true
                }
                .onChange(of: settings.scrollDirection) { _, _ in
                    cancelDrag()
                    resetPaging()
                    homeScroll.reset()
                    folderScroll.reset()
                    viewModel.firstVisibleIndex = 0
                    viewModel.selection = nil
                }
                .onChange(of: settings.iconSize) { _, _ in cancelDrag() }
                .onChange(of: proxy.size.height) { _, height in
                    cancelDrag()
                    panelHeight = height
                }
                .onChange(of: width) { _, new in
                    guard new > 1 else { return }
                    withTransaction(Transaction(animation: nil)) {
                        cancelDrag()
                        resetPaging()
                        pageWidth = new
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .orbitPadFocusSearch)) { _ in
                    guard folders.mode == .home, viewModel.openFolder == nil else { return }
                    searchFocused = true
                }
                .onReceive(NotificationCenter.default.publisher(for: .orbitPadBlurSearch)) { _ in
                    searchFocused = false
                }
                .onReceive(NotificationCenter.default.publisher(for: .orbitPadActivateSelection)) { _ in
                    activateKeyboardSelection()
                }
                .onReceive(NotificationCenter.default.publisher(for: .orbitPadDragOutside)) { note in
                    if let event = note.object as? NSEvent { exportDraggedApplication(event) }
                }
                .onReceive(NotificationCenter.default.publisher(for: .orbitPadWillDismissPanel)) { _ in
                    // Freeze a partially swiped page while the entire window fades.
                    isPresented = false
                    actions.cancelLaunch()
                    cancelDrag()
                }
                .onReceive(NotificationCenter.default.publisher(for: .orbitPadDidDismissPanel)) { _ in
                    // Only tear down the overlay after the fade. Closing it
                    // also publishes catalog changes deferred while it was open.
                    guard !isPresented else { return }
                    folders.preparedID = nil
                    forceCloseFolderState()
                    resetPaging()
                }
                .onReceive(NotificationCenter.default.publisher(for: .orbitPadWillPresentPanel)) { _ in
                    resetTransientStateForPresentation()
                    searchFocused = false
                    isPresented = true
                }
                .onReceive(NotificationCenter.default.publisher(for: .orbitPadEscape)) { _ in
                    handleEscape()
                }
        }
        .overlay { folderOverlay }
        .overlay {
            LiftedGridIcon(session: gridDragSession,
                           size: viewModel.openFolder == nil ? viewModel.geometry.iconSize : folderMetrics.iconSize)
        }
        .simultaneousGesture(pointerGesture)
        .onChange(of: pointerActive) { _, active in
            if !active { endPointer() }
        }
        .task(id: folderToPrepare?.id) { await prepareFolder() }
        .alert(settings.text(.moveToTrashTitle), isPresented: Binding(
            get: { actions.pendingTrash != nil },
            set: { if !$0 { actions.pendingTrash = nil } }
        ), presenting: actions.pendingTrash) { request in
            Button(settings.text(.moveToTrash), role: .destructive) {
                confirmTrash(request)
            }
            Button(settings.text(.cancel), role: .cancel) {}
        } message: { request in
            Text(settings.format(.moveToTrashMessage, request.app.displayName))
        }
        // Keep AppKit text fields at their native scale throughout the window fade.
        .environmentObject(IconCache.shared)
        .environmentObject(viewModel)
        .environment(\.landingAppID, gridDragSession.landing ? gridDragSession.item?.app?.id : nil)
        .environment(\.newAppIDs, viewModel.highlights.newIDs)
        .coordinateSpace(name: FolderHeroCoordinateSpace.name)
        .environment(\.folderFrameStore, folders.frames)
        .alert(settings.text(.unableToMoveToTrash), isPresented: Binding(
            get: { actions.trashError != nil },
            set: { if !$0 { actions.trashError = nil } }
        ), presenting: actions.trashError) { failure in
            if let permission = failure.permission {
                Button(settings.text(permission == .automation ? .openAutomation : .appManagement)) {
                    let pane = permission == .automation ? "Privacy_Automation" : "Privacy_AppBundles"
                    if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(pane)") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
            Button(settings.text(.showInFinder)) { LauncherService.showInFinder(failure.app.bundleURL) }
            Button(settings.text(.ok), role: .cancel) { actions.trashError = nil }
        } message: { failure in
            Text(failure.message)
        }
        .environment(\.wallpaperBrightness, settings.launcherAppearance.background == .image
                     ? settings.launcherAppearance.picture?.brightness : nil)
        .environment(\.launcherMaterial, settings.launcherAppearance.material)
        .environment(\.layoutDirection, settings.layoutDirection)
        .environment(\.locale, settings.locale)
        .preferredColorScheme(settings.colorScheme)
    }

    private func home(in size: CGSize) -> some View {
        let width = size.width
        return ZStack {
            let padding = LauncherLayout.verticalPadding(for: size.height)
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { handleBackgroundTap() }

            VStack(spacing: 0) {
                LauncherHeader(
                    width: width,
                    highlights: viewModel.isEditing ? AppHighlights() :
                        viewModel.highlights.forHeader(showFrequentApps: settings.showFrequentApps),
                    text: searchTextBinding, isFocused: $searchFocused,
                    onOpenSettings: {
                        guard !actions.isLaunching, !gridDragSession.isDragging else { return }
                        markItemInteraction()
                        onOpenSettings()
                    }
                ) { app in
                    guard canActivateHomeItem else { return }
                    markItemInteraction()
                    launch(app: app, itemId: "shortcut:" + app.id)
                }
                .padding(.top, padding)

                contentArea(width: width)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { handleBackgroundTap() }
                    .offset(y: LauncherLayout.searchGridSpacing)

                // A one-page layout has no dots. Reserve the same footer
                // so its icon centers still match drag and drop geometry.
                Color.clear
                    .frame(height: vertical ? 0 : LauncherLayout.pageControlHeight)
                    .overlay {
                        if !vertical, displayPages.count > 1, viewModel.searchQuery.isEmpty {
                            PagerUpdates(pager: pagerInteraction) { pager in
                                PageDotsView(
                                    count: displayPages.count,
                                    current: pager.target ?? pager.center ?? displayPage,
                                    onSelect: { snap(to: $0, width: width) }
                                )
                            }
                            .offset(y: min(10, padding))
                        }
                    }
                    .padding(.bottom, padding)
            }
            .environment(\.presentedFolderID, viewModel.openFolder?.id)
            // Fade only the home icons. The cutout follows the folder shell.
            .transaction { transaction in
                guard transaction.animation != nil, viewModel.openFolder != nil, !reduceMotion else { return }
                transaction.animation = FolderModeAnimation.homeFade(opening: folders.homeHidden)
            } body: { home in
                home.opacity(folders.homeHidden ? 0 : 1)
            }
            .mask { homeMask(in: size) }
            .allowsHitTesting(folders.mode == .home && viewModel.openFolder == nil)
            .accessibilityHidden(viewModel.openFolder != nil)
        }
    }

    private func handleEscape() {
        if gridDragSession.isDragging || pagerInteraction.pointerRoute == .paging {
            gridDragSession.cancelled = true
            cancelDrag(returnToOrigin: true)
            if pagerInteraction.pointerRoute == .paging {
                pagerInteraction.pointerRoute = .undecided
                finishPage(distance: 0, velocity: 0, width: pageWidth)
            }
            return
        }

        if actions.dismissAlert() { return }

        if viewModel.openFolder != nil {
            beginCloseFolder()
        } else if viewModel.isEditing {
            viewModel.isEditing = false
        } else {
            dismissPanel()
        }
    }

    private func resetTransientStateForPresentation() {
        actions.resetLaunch()
        cancelDrag()
        gridDragSession.cancelled = false
        pagerInteraction.pointerRoute = .undecided
        applySearchText("")
        actions.clearAlerts()
        viewModel.selection = nil
        viewModel.isEditing = false
        forceCloseFolderState()
        resetPaging()
    }

    func dismissPanel() {
        NotificationCenter.default.post(name: .orbitPadDismissPanel, object: nil)
    }

    private func handleBackgroundTap() {
        guard !actions.hasAlert, !actions.movingToTrash else { return }
        guard !pagerInteraction.isPaging, Date().timeIntervalSince(actions.lastInteraction) > 0.2 else { return }
        guard !gridDragSession.isDragging && !gridDragSession.cancelled else { return }
        if viewModel.openFolder != nil {
            beginCloseFolder()
        } else if searchFocused || (NSApp.keyWindow as? OrbitPadPanel)?.hadTextFocusOnMouseDown == true {
            searchFocused = false
        } else if viewModel.isEditing {
            viewModel.isEditing = false
        } else {
            dismissPanel()
        }
    }

    func markItemInteraction() {
        actions.lastInteraction = Date()
    }
}
