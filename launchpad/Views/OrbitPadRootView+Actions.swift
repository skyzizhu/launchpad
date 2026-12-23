import SwiftUI

extension OrbitPadRootView {
    // The source grid remains mounted until the page settles. Return and
    // accessibility actions can reach it even when hit testing is disabled.
    var canActivateHomeItem: Bool {
        isPresented && !pagerInteraction.isPaging && folders.mode == .home && viewModel.openFolder == nil
            && !actions.isLaunching && !actions.hasAlert && !actions.movingToTrash
            && !gridDragSession.isDragging && !gridDragSession.cancelled
    }

    func handleTap(_ item: GridItem) {
        guard canActivateHomeItem, !item.isVacant else { return }
        markItemInteraction()
        if gridDragSession.landing { gridDragSession.finish() }

        switch item {
        case .app(let app):
            launch(app: app, itemId: item.id, source: viewModel.searchQuery.isEmpty ? .launcher : .search)
        case .folder(let folder):
            beginOpenFolder(folder)
        }
    }

    func activateKeyboardSelection() {
        guard canActivateHomeItem, let item = viewModel.selectedItem ?? viewModel.searchResults.first else { return }
        clearSearchFocus()
        handleTap(item)
    }

    func launch(app: AppItem, itemId: String, source: AppDiscovery.LaunchSource = .launcher) {
        guard isPresented, !actions.isLaunching else { return }
        viewModel.selection = nil
        actions.launchingID = itemId

        withAnimation(LaunchpadAnimation.launchPressAnimation) {
            actions.phase = .pressing
        }

        actions.launchTask = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(LaunchpadAnimation.launchPressDuration)) }
            catch { return }
            guard isPresented, !Task.isCancelled, actions.launchingID == itemId else { return }
            actions.launchTask = nil
            withAnimation(LaunchpadAnimation.launchPressAnimation) {
                actions.phase = .released
            }
            launchAndDismiss(app, source: source)
        }
    }

    func launchAndDismiss(_ app: AppItem, source: AppDiscovery.LaunchSource) {
        Task { @MainActor [viewModel] in await viewModel.launch(app, source: source) }
        dismissPanel()
    }

    func showInFinder(_ item: GridItem) {
        markItemInteraction()
        guard let app = item.app else { return }
        LauncherService.showInFinder(app.bundleURL)
    }

    func remove(_ item: GridItem) {
        markItemInteraction()
        viewModel.hideFromGrid(itemId: item.id)
    }

    func confirmTrash(_ request: TrashRequest) {
        guard !actions.movingToTrash else { return }
        let app = request.app
        actions.movingToTrash = true
        Task {
            defer { actions.movingToTrash = false }
            do {
                try await viewModel.trash(request)
            } catch LauncherError.trashAutomationDenied {
                actions.trashError = (app, settings.text(.trashAutomationDenied), .automation)
            } catch CocoaError.userCancelled {
                return
            } catch {
                let denied = TrashTarget.needsAccess(error)
                let message = denied
                    ? settings.format(.trashFinderFallback, app.displayName) : error.localizedDescription
                actions.trashError = (app, message, denied ? .management : nil)
            }
        }
    }

    func requestTrash(_ item: GridItem) {
        markItemInteraction()
        guard !actions.movingToTrash, actions.pendingTrash == nil, !gridDragSession.isDragging,
              let app = item.app, app.canMoveToTrash else { return }
        guard let request = TrashRequest(app) else {
            actions.trashError = (app, settings.format(.trashFailed, app.displayName), nil)
            return
        }
        actions.pendingTrash = request
    }
}

/// State shared by grid icons, header shortcuts and the panel's alerts.
/// A pending launch stays locked through the panel fade.
@MainActor @Observable
final class LauncherItemState {
    var phase: LaunchpadIconLaunchPhase = .idle
    var launchingID: String?
    var pendingTrash: TrashRequest?
    enum TrashPermission { case automation, management }
    var trashError: (app: AppItem, message: String, permission: TrashPermission?)?
    var movingToTrash = false
    @ObservationIgnored var launchTask: Task<Void, Never>?
    @ObservationIgnored var lastInteraction = Date.distantPast

    var isLaunching: Bool { launchingID != nil }
    var hasAlert: Bool { pendingTrash != nil || trashError != nil }

    func cancelLaunch() {
        launchTask?.cancel()
        launchTask = nil
    }

    func resetLaunch() {
        cancelLaunch()
        phase = .idle
        launchingID = nil
    }

    func dismissAlert() -> Bool {
        if pendingTrash != nil {
            pendingTrash = nil
        } else if trashError != nil {
            trashError = nil
        } else {
            return false
        }
        return true
    }

    func clearAlerts() {
        pendingTrash = nil
        trashError = nil
    }
}
