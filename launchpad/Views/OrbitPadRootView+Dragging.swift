import SwiftUI

extension OrbitPadRootView {
    func exportDraggedApplication(_ event: NSEvent) {
        guard isPresented, !gridDragSession.cancelled,
              let operation = gridDragSession.operation, let app = operation.item.app,
              let panel = event.window as? OrbitPadPanel else { return }
        let size = viewModel.openFolder == nil ? viewModel.geometry.iconSize : folderMetrics.iconSize
        let view = panel.stage
        let point = view.convert(event.locationInWindow, from: nil)
        gridDragSession.move(to: CGPoint(x: point.x, y: view.bounds.height - point.y))
        let center = CGPoint(x: gridDragSession.position.x, y: view.bounds.height - gridDragSession.position.y)
        guard let item = ApplicationDrag.item(for: app, center: center, size: size) else { return }

        gridDragSession.isExporting = true
        updateDestination()
        view.beginExport { event in
            guard gridDragSession.operation === operation else { return }
            switch event {
            case .systemImageReady:
                gridDragSession.usingSystemImage = true
            case .move(let point):
                moveLiftedItem(to: point)
            case .leave:
                // Stop edge paging, folder hover and auto-scroll while outside.
                moveLiftedItem(to: CGPoint(x: -1, y: -1))
            case .drop(let point):
                finishDrag(at: point)
                resetPointerRoute()
            case .end:
                // A successful external drop and Escape both leave the layout intact.
                cancelDrag()
                resetPointerRoute()
            }
        }
        let session = view.beginDraggingSession(with: [item], event: event, source: panel)
        session.animatesToStartingPositionsOnCancelOrFail = false
    }

    func endPointer() {
        guard !gridDragSession.isExporting else { return }
        if gridDragSession.isDragging { cancelDrag(returnToOrigin: true) }
        if pagerInteraction.pointerRoute == .paging { finishPage(distance: 0, velocity: 0, width: pageWidth) }
        resetPointerRoute()
    }

    private func resetPointerRoute() {
        pagerInteraction.pointerRoute = .undecided
        gridDragSession.cancelled = false
        endPan()
    }

    private var gridTop: CGFloat {
        LauncherLayout.gridTop(for: panelHeight)
    }

    var pointerGesture: some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .local)
            .updating($pointerActive) { _, active, _ in active = true }
            .onChanged { value in
                // A drag that starts in the header belongs to its controls,
                // even if the pointer subsequently crosses into the grid.
                guard viewModel.openFolder != nil || value.startLocation.y >= gridTop || gridDragSession.isDragging else { return }
                guard isPresented, !actions.isLaunching, !gridDragSession.isExporting,
                      !gridDragSession.cancelled, !viewModel.isRenamingFolder,
                      !actions.hasAlert, !actions.movingToTrash else { return }
                if !gridDragSession.isDragging && pagerInteraction.pointerRoute == .undecided {
                    beginPointer(at: value.startLocation, translation: value.translation)
                }
                if gridDragSession.isDragging {
                    moveLiftedItem(to: value.location)
                } else if vertical {
                    activeScroll.pan(value.translation.height)
                } else if pagerInteraction.pointerRoute == .paging {
                    trackPage(distance: value.translation.width, width: pageWidth)
                }
            }
            .onEnded { value in
                guard !gridDragSession.isExporting else { return }
                defer {
                    pagerInteraction.pointerRoute = .undecided
                    endPan()
                }
                guard !gridDragSession.cancelled else { return }
                if gridDragSession.isDragging {
                    finishDrag(at: value.location)
                } else if pagerInteraction.pointerRoute == .paging {
                    markItemInteraction()
                    trackPage(distance: value.translation.width, width: pageWidth)
                    finishPage(distance: value.translation.width, velocity: value.velocity.width, width: pageWidth)
                }
            }
    }

    private var activeScroll: GridScrollState { viewModel.openFolder == nil ? homeScroll : folderScroll }

    private func endPan() {
        homeScroll.panOrigin = nil
        folderScroll.panOrigin = nil
    }

    private func beginPointer(at start: CGPoint, translation: CGSize) {
        pagerInteraction.pointerRoute = .nonPaging
        if gridDragSession.landing { gridDragSession.finish() }
        let page = displayPage
        guard displayPages.indices.contains(page) else { return }
        if let folder = viewModel.openFolder {
            guard folders.mode == .folder(folder.id),
                  folderMetrics.panelRect.contains(start) else { return }
            guard let source = folderMetrics.dragSource(at: start, children: folder.children,
                                                        page: gridDragSession.folderPage, vertical: vertical,
                                                        offset: folderScroll.offset, rtl: rtl) else {
                if vertical { folderScroll.panOrigin = folderScroll.offset }
                return
            }
            lift(.app(source.app), from: start, center: source.center)
            return
        }
        guard viewModel.searchQuery.isEmpty, folders.mode == .home else { return }
        let point = gridPoint(start)
        let items = homeItems
        let geometry = vertical ? viewModel.geometry.continuous(itemCount: items.count) : viewModel.geometry
        let height = vertical ? homeScroll.viewport : geometry.fullPageGridHeight
        guard start.y >= gridTop, start.y < gridTop + height else { return }
        if !pagerInteraction.isPaging, let index = geometry.dragSource(at: point, count: items.count, label: { items[$0].displayName }),
           !items[index].isVacant {
            let item = items[index]
            lift(item, from: start, center: iconPosition(index))
        } else if vertical {
            viewModel.selection = nil
            homeScroll.panOrigin = homeScroll.offset
        } else if canPage, abs(translation.width) >= abs(translation.height) {
            pagerInteraction.pointerRoute = .paging
        }
    }

    private func iconPosition(_ index: Int) -> CGPoint {
        var center = viewModel.geometry.iconCenter(index)
        if settings.layoutDirection == .rightToLeft { center.x = pageWidth - center.x }
        center.y += gridTop - (vertical ? homeScroll.offset : 0)
        return center
    }

    private func gridPoint(_ position: CGPoint) -> CGPoint {
        CGPoint(x: settings.layoutDirection == .rightToLeft ? pageWidth - position.x : position.x,
                y: position.y - gridTop + (vertical ? homeScroll.offset : 0))
    }

    private func lift(_ item: GridItem, from start: CGPoint, center: CGPoint) {
        markItemInteraction()
        viewModel.selection = nil
        let offset = CGSize(width: center.x - start.x, height: center.y - start.y)
        let operation = viewModel.beginDrag(item, vertical: vertical)
        gridDragSession.begin(operation, offset: offset, homeOffset: homeScroll.offset, folderOffset: folderScroll.offset)
    }

    private func updateEdgeScroll() {
        let drag = gridDragSession
        let inFolder = viewModel.openFolder != nil
        let scroll = activeScroll
        let top = inFolder ? folderMetrics.panelRect.minY : gridTop
        let speed = DragScrollDriver.velocity(y: drag.pointer.y - top, height: scroll.viewport)
        guard scroll.limit > 0, !inFolder || folderMetrics.panelRect.contains(drag.pointer),
              speed < 0 ? scroll.offset > 0 : scroll.offset < scroll.limit else {
            drag.autoScroll.stop()
            return
        }
        drag.autoScroll.update(window: NSApp.keyWindow ?? NSApp.currentEvent?.window, velocity: speed) { delta in
            guard drag.isDragging, scroll === activeScroll,
                  delta < 0 ? scroll.offset > 0 : scroll.offset < scroll.limit else {
                drag.autoScroll.stop()
                return
            }
            scroll.scroll(to: scroll.offset + delta)
        }
    }

    private var rtl: Bool { settings.layoutDirection == .rightToLeft }
    private var panelBounds: CGRect { CGRect(x: 0, y: 0, width: pageWidth, height: panelHeight) }

    private func moveLiftedItem(to location: CGPoint) {
        gridDragSession.move(to: location)
        updateDestination()
    }

    /// SwiftUI supplies geometry and renders effects. The operation owns every
    /// slot lookup and the session owns all hover deadlines.
    func updateDestination(releasing: Bool = false) {
        let drag = gridDragSession
        guard let operation = drag.operation else { return }
        guard panelBounds.contains(drag.pointer) else {
            drag.autoScroll.stop()
            drag.track(.inactive, perform: handleDragCue)
            return
        }
        if vertical { updateEdgeScroll() }
        guard !pagerInteraction.isPaging else { return }
        let target: GridDragDestination
        if viewModel.openFolder != nil {
            target = operation.folderTarget(point: drag.pointer, iconCenter: drag.position,
                                            metrics: folderMetrics, folderPage: drag.folderPage,
                                            offset: folderScroll.offset, rtl: rtl, releasing: releasing)
        } else {
            // Align what the user sees, even when lifting by the label or
            // corner. Only page turning follows the pointer at the edge.
            target = operation.homeTarget(point: gridPoint(drag.position), pointerX: gridPoint(drag.pointer).x,
                                          width: pageWidth, geometry: viewModel.geometry, previous: drag.destination,
                                          scrolling: drag.autoScroll.isScrolling, releasing: releasing)
        }
        drag.track(target, perform: handleDragCue)
    }

    private func handleDragCue(_ cue: DragTimeline.Action) {
        let drag = gridDragSession
        guard let operation = drag.operation else { return }
        switch cue {
        case .arm:
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        case .open:
            guard !folders.transitioning, viewModel.openFolder == nil,
                  case .hover(let target, _, _) = drag.destination,
                  let folder = operation.enterFolder(target, at: drag.pointer) else { return }
            drag.clearTarget()
            drag.autoScroll.stop()
            beginOpenFolder(folder)
        case .exit:
            guard operation.leaveFolder() else { return }
            drag.clearTarget()
            drag.autoScroll.stop()
            if !viewModel.searchQuery.isEmpty {
                viewModel.searchQuery = ""
                viewModel.updateSearch()
            }
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.18)) { forceCloseFolderState() }
            updateDestination()
        case .turn(let page):
            guard !pagerInteraction.isPaging, operation.preparePage(page) else { return }
            drag.clearTarget()
            snap(to: page, width: pageWidth, duration: 0.22)
            if !pagerInteraction.isPaging { updateDestination() }
        case .turnFolder(let page):
            drag.clearTarget()
            drag.folderPage = page
            updateDestination()
        case .highlight, .preview:
            break
        }
    }

    private func finishDrag(at location: CGPoint) {
        let drag = gridDragSession
        guard let operation = drag.operation else { return }
        markItemInteraction()
        guard panelBounds.contains(location) else { cancelDrag(); return }
        drag.move(to: location)
        if let targetPage = pagerInteraction.target, pagerInteraction.isPaging {
            operation.page = targetPage
            resetPaging()
        }
        updateDestination(releasing: true)
        if drag.destination == .eject { handleDragCue(.exit) }
        guard let placement = operation.placement(for: drag.destination, armed: drag.appearance.armed),
              viewModel.endDrag(operation, placement: placement) else { cancelDrag(returnToOrigin: true); return }
        drag.endProjection()
        resetPaging()
        landDraggedItem(operation)
    }

    /// Resolve the landing slot only after the preview has been removed.
    /// Until landing completes the grid keeps a transparent placeholder.
    private func landDraggedItem(_ operation: GridDragOperation) {
        let drag = gridDragSession
        if let folder = viewModel.openFolder, let app = operation.item.app,
           let index = folder.children.firstIndex(where: { $0.id == app.id }) {
            let metrics = folderMetrics
            if metrics.requiresScrolling && !vertical { drag.folderPage = index / metrics.pageCapacity }
            if let target = operation.springTarget,
               let slot = homeItems.firstIndex(where: { $0.id == target }) {
                folders.sourceFrame = folderBounds(at: slot)
            }
            let center = metrics.iconCenter(at: index, vertical: vertical, offset: folderScroll.offset, rtl: rtl)
            drag.land(at: center, reduceMotion: reduceMotion || !metrics.panelRect.contains(center))
        } else if let index = homeItems.firstIndex(where: { $0.id == operation.item.id }) {
            drag.land(at: iconPosition(index), reduceMotion: reduceMotion)
        } else if let app = operation.item.app, landInFolder(app) {
            return
        } else {
            drag.finish()
        }
    }

    private func folderBounds(at slot: Int) -> CGRect {
        let center = iconPosition(slot)
        let edge = viewModel.geometry.iconSize * LaunchIconShape.artworkRatio
        return CGRect(x: center.x - edge / 2, y: center.y - edge / 2, width: edge, height: edge)
    }

    private func landInFolder(_ app: AppItem) -> Bool {
        let items = homeItems
        guard let slot = items.firstIndex(where: { $0.folder?.children.last?.id == app.id }),
              let folder = items[slot].folder else { return false }
        let bounds = folderBounds(at: slot)
        let size = viewModel.geometry.iconSize
        let thumbnails = FolderThumbnailLayout(bounds: bounds, count: folder.children.count)
        let index = folder.children.count - 1
        let point = index < 9 ? thumbnails.center(index) : CGPoint(x: bounds.midX, y: bounds.midY)
        gridDragSession.land(at: point, scale: index < 9 ? thumbnails.edge / size : 0.01, reduceMotion: reduceMotion)
        return true
    }

    func cancelDrag(returnToOrigin: Bool = false) {
        let drag = gridDragSession
        guard let operation = drag.operation else {
            if drag.landing { drag.finish() }
            return
        }
        let returnInPlace = drag.cancelProjection(
            allowReturn: returnToOrigin && isPresented && !reduceMotion
                && !pagerInteraction.isPaging && panelBounds.contains(drag.position),
            homeOffset: homeScroll.offset, folderOffset: folderScroll.offset
        )
        if operation.springTarget != nil {
            forceCloseFolderState()
        }
        if viewModel.openFolder != nil {
            drag.folderPage = drag.sourceFolderPage
            if vertical { folderScroll.scroll(to: drag.sourceFolderOffset) }
        } else if vertical {
            homeScroll.scroll(to: drag.sourceHomeOffset)
        }
        if pointerActive { drag.cancelled = true }
        viewModel.endDrag(operation, placement: nil)
        resetPaging()
        if returnInPlace { landDraggedItem(operation) }
        markItemInteraction()
    }
}
