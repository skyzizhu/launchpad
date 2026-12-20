import SwiftUI

extension OrbitPadRootView {
    func pagedGrid(width: CGFloat) -> some View {
        let stableWidth = width > 1 ? width : max(pageWidth, 1)
        return ZStack {
            ZStack {
                if displayPages.indices.contains(displayPage) {
                    let page = displayPages[displayPage]
                    let selection = viewModel.selection?.section == displayPage ? viewModel.selection : nil
                    itemGrid(page: page, geometry: viewModel.geometry, section: displayPage, selection: selection)
                        .id(page.id)
                        .frame(width: stableWidth)
                        .allowsHitTesting(!pagerInteraction.isPaging)
                }
                PagerUpdates(pager: pagerInteraction) { pager in
                    let pages = displayPages
                    ForEach(PagingMotion.previews(around: pager.center ?? displayPage,
                                                  source: displayPage, count: pages.count)) { slot in
                        PagePreview(page: pages[slot.index], geometry: viewModel.geometry,
                                    hiddenID: gridDragSession.item?.id, isEditing: editingGrid)
                            .equatable()
                            .frame(width: stableWidth)
                            .offset(x: CGFloat(slot.index - displayPage) * stableWidth)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            }
            .modifier(PageTranslation(pager: pagerInteraction, width: stableWidth))
            .transaction { transaction in
                if !isPresented {
                    transaction.animation = nil
                }
            }

            PagerUpdates(pager: pagerInteraction) { pager in
                HorizontalPagerEventView(
                    enabled: canPage && pagerInteraction.pointerRoute != .paging,
                    settling: isPresented && pager.target != nil,
                    onFrame: { advancePage(by: $0, width: stableWidth) }
                ) { action in
                    switch action {
                    case .step(let step):
                        requestPage(step: step, width: stableWidth)
                    case .offset(let distance):
                        trackPage(distance: distance, width: stableWidth)
                    case .release(let distance, let velocity):
                        finishPage(distance: distance, velocity: velocity, width: stableWidth)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(false)

        }
        .frame(width: stableWidth, alignment: .leading)
        .contentShape(Rectangle())
        .clipped()
        .onChange(of: canPage) { _, enabled in
            if isPresented && !enabled && !gridDragSession.isDragging &&
                (pagerInteraction.isPaging || pagerInteraction.pointerRoute != .undecided) {
                resetPaging()
            }
        }
        .onChange(of: displayPages.count) { _, _ in
            pagerInteraction.invalidatePreviews()
            if !gridDragSession.isDragging { resetPaging() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .orbitPadPageLeft)) { _ in
            requestPage(step: -1, width: width)
        }
        .onReceive(NotificationCenter.default.publisher(for: .orbitPadPageRight)) { _ in
            requestPage(step: 1, width: width)
        }
    }

    var canPage: Bool {
        !vertical && isPresented && folders.mode == .home && !actions.isLaunching && !actions.hasAlert
            && viewModel.searchQuery.isEmpty && viewModel.openFolder == nil && !gridDragSession.isDragging
            && displayPages.count > 1 && displayPages.indices.contains(displayPage)
    }

    func resetPaging() {
        pagerInteraction.reset(to: displayPage)
    }

    func trackPage(distance: CGFloat, width: CGFloat) {
        guard canPage else { return }
        if !pagerInteraction.isPaging { OrbitPadPanel.dismissToolTips() }
        if gridDragSession.landing { gridDragSession.finish() }
        if let center = pagerInteraction.track(distance: distance, width: width,
                                               source: displayPage, count: displayPages.count) {
            preloadPage(center)
        }
    }

    private func preloadPage(_ page: Int) {
        IconCache.shared.preloadAsync(pages: displayPages, around: page)
    }

    func finishPage(distance: CGFloat, velocity: CGFloat, width: CGFloat) {
        guard canPage, let destination = pagerInteraction.destination(
            distance: distance, velocity: velocity, width: width, count: displayPages.count
        ) else { return }
        snap(to: destination, width: width, releaseVelocity: -velocity / max(width, 1))
    }

    private func requestPage(step: Int, width: CGFloat) {
        guard canPage else { return }
        let source = displayPage
        let base = pagerInteraction.target ?? source
        let destination = OrbitPadViewModel.keyboardPageTarget(
            currentPage: source,
            pendingTarget: pagerInteraction.target,
            pageCount: displayPages.count,
            step: step
        )
        guard destination != base else { return }

        snap(to: destination, width: width)
    }

    func snap(
        to index: Int, width: CGFloat, releaseVelocity: CGFloat? = nil,
        duration: TimeInterval = PagingMotion.snapDuration
    ) {
        if gridDragSession.landing { gridDragSession.finish() }
        let source = displayPage
        let destination = min(max(0, index), max(0, displayPages.count - 1))
        if !pagerInteraction.isPaging && destination != source { OrbitPadPanel.dismissToolTips() }
        preloadPage(destination)
        if !pagerInteraction.settle(to: destination, source: source, width: width, velocity: releaseVelocity,
                                    duration: duration, reduceMotion: reduceMotion) {
            selectDisplayPage(destination)
        }
    }

    private func advancePage(by interval: TimeInterval, width: CGFloat) {
        switch pagerInteraction.advance(by: interval, width: width, source: displayPage, count: displayPages.count) {
        case .unchanged:
            break
        case .preload(let center):
            preloadPage(center)
        case .arrived(let destination):
            withTransaction(Transaction(animation: nil)) {
                selectDisplayPage(destination)
                resetPaging()
            }
            if gridDragSession.isDragging { updateDestination() }
        }
    }
}

/// Swipes frequently replace the snap target or enter a neighboring page.
/// Observe those changes locally, without laying out the entire launcher.
struct PagerUpdates<Content: View>: View {
    let pager: PagerInteractionState
    @ViewBuilder let content: (PagerInteractionState) -> Content

    var body: some View { content(pager) }
}

/// Isolate per-frame observation from the search field and icon grids.
private struct PageTranslation: ViewModifier {
    let pager: PagerInteractionState
    let width: CGFloat

    func body(content: Content) -> some View {
        content.offset(x: -pager.displacement * width)
    }
}
