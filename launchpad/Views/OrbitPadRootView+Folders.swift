import SwiftUI

extension OrbitPadRootView {
    @ViewBuilder
    var folderOverlay: some View {
        if pageWidth > 1, let folder = viewModel.openFolder ?? preparedFolder {
            let presented = viewModel.openFolder != nil
            FolderExpansionView(
                viewModel: viewModel,
                folder: folder,
                mode: folders.mode,
                heroPresented: presented,
                expanded: folders.homeHidden,
                onReady: { expandFolder(folder.id) },
                sourceFrame: folders.frame(for: folder.id),
                onRequestClose: beginCloseFolder,
                onLaunchApp: launchFolderApp,
                drag: gridDragSession,
                scroll: folderScroll,
                onDragScroll: { if gridDragSession.isDragging { updateDestination() } }
            )
            .id(folder.id)
            .opacity(presented ? 1 : 0)
            .allowsHitTesting(presented)
            .accessibilityHidden(!presented)
            .transition(.identity)
        }
    }

    func prepareFolder() async {
        // Prepare one grid at rest. Never construct a hidden grid for every
        // folder, or do this work while the user is moving between pages.
        guard let folder = folderToPrepare, folder.id != folders.preparedID else { return }
        do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
        guard isPresented, !Task.isCancelled, !pagerInteraction.isPaging, viewModel.openFolder == nil else { return }
        folders.preparedID = folder.id
    }

    @ViewBuilder
    func homeMask(in size: CGSize) -> some View {
        if let folder = viewModel.openFolder, !reduceMotion {
            let metrics = FolderPanelMetrics(size: size, itemCount: folder.children.count, iconPreference: settings.iconSize)
            let source = folders.frame(for: folder.id)
            let shell = metrics.shell(from: source, progress: folders.homeHidden ? 1 : 0)
            FolderHomeMask(shell: shell)
                .overlay {
                    // Clear a soft oval behind the moving name before the
                    // title becomes readable. No full-grid blur or snapshot.
                    let radius = metrics.titleWidth * 0.68
                    RadialGradient(stops: [.init(color: .black, location: 0.65),
                                           .init(color: .clear, location: 1)],
                                   center: .center, startRadius: 0, endRadius: radius)
                        .frame(width: radius * 2, height: radius * 2)
                        .scaleEffect(x: 1, y: 62 / max(1, radius))
                        .position(shell.titleCenter)
                        .modifier(FolderFade(progress: shell.progress, layer: .titleBackdrop, reduceMotion: false))
                        .blendMode(.destinationOut)
                }
                .compositingGroup()
        } else {
            Rectangle()
        }
    }

    private var preparedFolder: FolderItem? {
        guard let preparedFolderID = folders.preparedID else { return nil }
        return homeItems.lazy.compactMap(\.folder).first { $0.id == preparedFolderID }
    }

    var folderToPrepare: FolderItem? {
        guard isPresented, pageWidth > 1, !pagerInteraction.isPaging, !gridDragSession.isDragging, viewModel.openFolder == nil,
              viewModel.searchQuery.isEmpty else { return nil }
        return homeItems.filter { !$0.isVacant }.compactMap(\.folder).max { $0.children.count < $1.children.count }
    }

    var folderMetrics: FolderPanelMetrics {
        FolderPanelMetrics(size: CGSize(width: pageWidth, height: panelHeight),
                           itemCount: viewModel.openFolder?.children.count ?? 0,
                           iconPreference: settings.iconSize)
    }

    func beginOpenFolder(_ folder: FolderItem) {
        guard actions.phase == .idle, folders.beginOpening(folder.id) else { return }
        folderScroll.reset()
        gridDragSession.folderPage = 0
        clearSearchFocus()
        viewModel.openFolderItem(folder)
    }

    private func expandFolder(_ id: UUID) {
        guard let token = folders.expansionToken(for: id) else { return }
        withAnimation(FolderModeAnimation.transition(opening: true, reduceMotion: reduceMotion),
                      completionCriteria: .logicallyComplete) {
            folders.expand()
        } completion: {
            folders.finishOpening(id, token: token)
        }
    }

    func beginCloseFolder(_ request: FolderExpansionView.CloseRequest = .escapeOrBackground) {
        guard let folder = viewModel.openFolder, !folders.isClosing, !gridDragSession.isDragging else { return }
        if viewModel.endFolderRename(), request != .closeButton { return }
        let token = folders.beginClosing(folder.id)
        withAnimation(FolderModeAnimation.transition(opening: false, reduceMotion: reduceMotion),
                      completionCriteria: .removed) {
            folders.collapse()
        } completion: {
            guard folders.canFinishClosing(token) else { return }
            forceCloseFolderState()
        }
    }

    func forceCloseFolderState() {
        clearSearchFocus()
        viewModel.closeFolder()
        folders.reset()
    }

    private func launchFolderApp(_ app: AppItem) {
        guard isPresented, let folder = viewModel.openFolder, folders.mode == .folder(folder.id),
              folder.children.contains(where: { $0.id == app.id && !$0.isHidden }) else { return }
        folders.beginClosing(folder.id)
        viewModel.launch(app)
        dismissPanel()
    }
}
