//
//  PageGridView.swift
//  OrbitPad
//
//  Renders one page of icons as a centered grid using the resolved geometry.
//

import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

struct PageGridView: View, Equatable {
    @ObservedObject var dragSession: GridDragSession
    @EnvironmentObject private var settings: AppSettings
    let page: Page
    let geometry: GridGeometry
    let language: AppSettings.Language
    let isEditing: Bool
    let selection: IndexPath?
    let section: Int
    let openingItemId: String?
    let launchPhase: LaunchpadIconLaunchPhase
    let launchingItemId: String?
    var onItemTap: (GridItem) -> Void
    var onItemOpen: (GridItem) -> Void
    var onItemShowInFinder: (GridItem) -> Void
    var onItemRemove: (GridItem) -> Void
    var onItemDeleteRequest: (GridItem) -> Void
    var onBeginEditing: () -> Void
    var onItemPointerDown: () -> Void
    var onItemHoverChange: (String, Bool) -> Void
    var onItemContext: (GridItem, NSPoint) -> Void
    var onDragStarted: (String) -> Void
    var onReorderPreview: (String, String) -> Void
    var onDragCancelled: () -> Void
    /// Called with (droppedItemId, targetItem) when one icon is dropped on another.
    var onItemDragDrop: (String, GridItem, GridDropAction) -> Void
    /// Called when an item is released over an unused slot on this page.
    var onPageDragDrop: (String, Int) -> Void

    static func == (lhs: PageGridView, rhs: PageGridView) -> Bool {
        lhs.dragSession === rhs.dragSession
            && lhs.page == rhs.page
            && lhs.geometry == rhs.geometry
            && lhs.language == rhs.language
            && lhs.isEditing == rhs.isEditing
            && lhs.selection == rhs.selection
            && lhs.section == rhs.section
            && lhs.openingItemId == rhs.openingItemId
            && lhs.launchPhase == rhs.launchPhase
            && lhs.launchingItemId == rhs.launchingItemId
    }

    var body: some View {
        let columns: [SwiftUI.GridItem] = Array(
            repeating: SwiftUI.GridItem(.fixed(geometry.cellWidth),
                                        spacing: geometry.interitemSpacing),
            count: geometry.columns
        )
        let fullGridHeight = geometry.fullPageGridHeight

        LazyVGrid(columns: columns,
                  spacing: geometry.lineSpacing) {
            ForEach(Array(page.items.enumerated()), id: \.element.id) { index, item in
                AppIconView(
                    item: item,
                    geometry: geometry,
                    // Slot movement is substantially smoother when the edit
                    // jiggle is paused for the duration of an active drag.
                    // It resumes as soon as the pointer is released.
                    isEditing: isEditing && !dragSession.isDragging,
                    isSelected: (selection == IndexPath(item: index, section: section)),
                    phase: Double(index % 5) * 0.31,
                    isDropTarget: dragSession.hoveredTargetId == item.id,
                    isFolderMergeCandidate: dragSession.phase == .armingFolder(item.id),
                    isFolderMergeTarget: dragSession.mergeTargetId == item.id,
                    isOpening: openingItemId == item.id,
                    launchPhase: launchPhase,
                    launchingItemId: launchingItemId,
                    onClick: { onItemTap(item) },
                    onOpen: { onItemOpen(item) },
                    onShowInFinder: { onItemShowInFinder(item) },
                    onRemove: { onItemRemove(item) },
                    onDeleteRequest: { onItemDeleteRequest(item) },
                    onBeginEditing: onBeginEditing,
                    onPointerDown: onItemPointerDown,
                    onContext: { point in onItemContext(item, point) }
                )
                .onHover { isInside in
                    onItemHoverChange(item.id, isInside)
                }
                .onDrag {
                    onItemPointerDown()
                    onDragStarted(item.id)
                    dragSession.beginDragging(
                        item,
                        sourcePage: section,
                        onCancel: onDragCancelled,
                        onFallbackDrop: onItemDragDrop,
                        onFallbackPageDrop: onPageDragDrop
                    )
                    return NSItemProvider(
                        object: GridDragPayload(itemId: item.id, isApp: item.app != nil).encoded as NSString
                    )
                } preview: {
                    dragPreview(for: item)
                }
                .onDrop(
                    of: [.plainText],
                    delegate: GridItemDropDelegate(
                        target: item,
                        mergeZone: folderMergeZone,
                        dragSession: dragSession,
                        onReorderPreview: onReorderPreview,
                        onDrop: onItemDragDrop
                    )
                )
                .accessibilityElement(children: .contain)
                .accessibilityLabel(
                    settings.format(.gridItemAccessibility, index + 1, section + 1)
                )
            }

            if page.items.count < geometry.capacity {
                ForEach(page.items.count..<geometry.capacity, id: \.self) { _ in
                    Color.clear
                        .frame(
                            width: geometry.cellWidth,
                            height: geometry.iconSize + 36
                        )
                        .contentShape(Rectangle())
                        .onDrop(
                            of: [.plainText],
                            delegate: EmptyPageSlotDropDelegate(
                                pageIndex: section,
                                dragSession: dragSession,
                                onDrop: onPageDragDrop
                            )
                        )
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(.horizontal, geometry.horizontalInset)
        .padding(.top, geometry.topInset)
        .padding(.bottom, geometry.bottomInset)
        .frame(height: fullGridHeight, alignment: .top)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        // Keep slot motion local to the grid. Animating the view-model mutation
        // from OrbitPadRootView also animated the pager and every surrounding
        // layer, which made reorder previews feel heavy and occasionally hitch.
        .animation(GridDragConfiguration.reorderAnimation, value: page.items.map(\.id))
    }

    @ViewBuilder
    private func dragPreview(for item: GridItem) -> some View {
        Group {
            switch item {
            case .app(let app):
                Image(nsImage: IconCache.shared.appIcon(for: app))
                    .resizable()
                    .scaledToFit()
            case .folder(let folder):
                Image(nsImage: IconCache.shared.folderIcon(for: folder))
                    .resizable()
                    .scaledToFit()
            }
        }
        .frame(width: geometry.iconSize, height: geometry.iconSize)
        .shadow(color: .black.opacity(0.28), radius: 4, y: 2)
    }

    private var folderMergeZone: CGRect {
        let edge = geometry.iconSize * GridDragConfiguration.mergeZoneScale
        return CGRect(
            x: (geometry.cellWidth - edge) / 2,
            y: 6 + (geometry.iconSize - edge) / 2,
            width: edge,
            height: edge
        )
    }

}

private struct EmptyPageSlotDropDelegate: DropDelegate {
    let pageIndex: Int
    let dragSession: GridDragSession
    let onDrop: (String, Int) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        dragSession.canDrop(onBlankPage: pageIndex)
    }

    func dropEntered(info: DropInfo) {
        dragSession.enteredBlankPage(pageIndex)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard dragSession.canDrop(onBlankPage: pageIndex) else { return nil }
        dragSession.enteredBlankPage(pageIndex)
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        dragSession.exitedBlankPage(pageIndex)
    }

    func performDrop(info: DropInfo) -> Bool {
        guard let draggedItemId = dragSession.resolvePageDrop(on: pageIndex) else {
            if dragSession.commitLastValidDropIfPossible() {
                return true
            }
            dragSession.finish()
            return false
        }
        dragSession.finish(committed: true)
        onDrop(draggedItemId, pageIndex)
        return true
    }
}

private struct GridDragPayload {
    let itemId: String
    let isApp: Bool

    var encoded: String {
        "orbitpad-grid-item:\(isApp ? "app" : "folder"):\(itemId)"
    }

    init(itemId: String, isApp: Bool) {
        self.itemId = itemId
        self.isApp = isApp
    }
}

enum GridDropAction: Equatable {
    case reorder
    case mergeIntoFolder
}

enum GridDragPhase: Equatable {
    case idle
    case reordering
    case armingFolder(String)
    case folderArmed(String)
}

enum GridDragConfiguration {
    /// Creating a new folder is slightly more deliberate than adding an app
    /// to an existing folder, reducing accidental folder creation while the
    /// user is only trying to reorder icons.
    static let createFolderActivationDelay: TimeInterval = 0.35
    static let existingFolderActivationDelay: TimeInterval = 0.30
    /// The merge target is intentionally smaller than the app icon. The rest
    /// of the cell remains available for ordinary reordering.
    static let mergeZoneScale: CGFloat = 0.72
    /// SwiftUI may briefly report `dropExited` when a live reorder moves the
    /// destination view. Keep a tiny grace period for that framework quirk,
    /// but never retain a stale drop target for the rest of the drag.
    static let targetExitGrace: TimeInterval = 0.10
    static var reorderAnimation: Animation {
        .interactiveSpring(response: 0.30, dampingFraction: 0.92, blendDuration: 0.12)
    }

    static func mergeActivationDelay(for target: GridItem) -> TimeInterval {
        target.isFolder ? existingFolderActivationDelay : createFolderActivationDelay
    }
}

enum GridDropPolicy {
    static func action(
        draggedItemIsApp: Bool,
        target: GridItem,
        location: CGPoint,
        mergeZone: CGRect,
        mergePreviewActive: Bool
    ) -> GridDropAction {
        let targetCanAcceptApp = target.folder?.isFull != true
        let shouldMerge = draggedItemIsApp
            && targetCanAcceptApp
            && mergeZone.contains(location)
            && mergePreviewActive
        return shouldMerge ? .mergeIntoFolder : .reorder
    }
}

private struct GridItemDropDelegate: DropDelegate {
    let target: GridItem
    let mergeZone: CGRect
    let dragSession: GridDragSession
    let onReorderPreview: (String, String) -> Void
    let onDrop: (String, GridItem, GridDropAction) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        dragSession.canDrop(on: target)
    }

    func dropEntered(info: DropInfo) {
        dragSession.entered(target)
    }

    func dropExited(info: DropInfo) {
        dragSession.exited(target)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        if let draggedItemId = dragSession.updated(
            target,
            location: info.location,
            mergeZone: mergeZone
        ) {
            onReorderPreview(draggedItemId, target.id)
        }
        return DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        guard let result = dragSession.resolveDrop(
            on: target,
            location: info.location,
            mergeZone: mergeZone
        ) else {
            // After a live reorder, the dragged item's own view can move under
            // the pointer and receive mouse-up. That is not a cancellation:
            // commit the last slot that produced the visible preview.
            if dragSession.commitLastValidDropIfPossible() {
                return true
            }
            dragSession.finish()
            return false
        }
        var transaction = Transaction()
        transaction.animation = nil
        withTransaction(transaction) {
            dragSession.finish(committed: true)
        }
        onDrop(result.itemId, target, result.action)
        return true
    }
}

@MainActor
final class GridDragSession: ObservableObject {
    @Published private(set) var hoveredTargetId: String?
    @Published private(set) var mergeTargetId: String?
    @Published private(set) var isDragging = false
    @Published private(set) var phase: GridDragPhase = .idle

    private var draggedItemId: String?
    private var draggedItemIsApp = false
    private var mergeCandidateId: String?
    /// Last target that produced a valid slot preview. Keep it even after the
    /// target view moves out from under the pointer during the slot animation.
    private var lastValidTarget: GridItem?
    private var sourcePageIndex: Int?
    private var lastValidPageIndex: Int?
    private var mergeWorkItem: DispatchWorkItem?
    private var targetExitWorkItem: DispatchWorkItem?
    private var mouseUpMonitor: Any?
    private var cancellationHandler: (() -> Void)?
    private var fallbackDropHandler: ((String, GridItem, GridDropAction) -> Void)?
    private var fallbackPageDropHandler: ((String, Int) -> Void)?

    func beginDragging(
        _ item: GridItem,
        sourcePage: Int? = nil,
        onCancel: @escaping () -> Void,
        onFallbackDrop: ((String, GridItem, GridDropAction) -> Void)? = nil,
        onFallbackPageDrop: ((String, Int) -> Void)? = nil
    ) {
        if isDragging, draggedItemId == item.id { return }
        cancelMergePreview()
        cancelTargetExitExpiry()
        draggedItemId = item.id
        draggedItemIsApp = item.app != nil
        sourcePageIndex = sourcePage
        cancellationHandler = onCancel
        fallbackDropHandler = onFallbackDrop
        fallbackPageDropHandler = onFallbackPageDrop
        isDragging = true
        phase = .reordering
        hoveredTargetId = nil
        lastValidTarget = nil
        lastValidPageIndex = nil
        installMouseUpMonitor()
    }

    func entered(_ target: GridItem) {
        guard target.id != draggedItemId else { return }
        cancelTargetExitExpiry()
        if hoveredTargetId != target.id {
            hoveredTargetId = target.id
        }
        lastValidTarget = target
        lastValidPageIndex = nil
        cancelMergeCandidate()
        setPhase(.reordering)
    }

    func updated(_ target: GridItem, location: CGPoint, mergeZone: CGRect) -> String? {
        guard let draggedItemId, target.id != draggedItemId else { return nil }
        cancelTargetExitExpiry()
        if hoveredTargetId != target.id {
            hoveredTargetId = target.id
        }
        lastValidTarget = target
        lastValidPageIndex = nil

        guard draggedItemIsApp,
              target.folder?.isFull != true,
              mergeZone.contains(location) else {
            cancelMergeCandidate()
            setPhase(.reordering)
            return draggedItemId
        }

        guard mergeCandidateId != target.id,
              mergeTargetId != target.id else { return nil }

        let targetId = target.id
        cancelMergeCandidate()
        mergeCandidateId = targetId
        setPhase(.armingFolder(targetId))
        let workItem = DispatchWorkItem { [weak self] in
            guard let self,
                  self.hoveredTargetId == targetId,
                  self.mergeCandidateId == targetId,
                  self.draggedItemId != targetId else { return }
            if self.mergeTargetId != targetId {
                self.mergeTargetId = targetId
            }
            self.setPhase(.folderArmed(targetId))
            NSHapticFeedbackManager.defaultPerformer.perform(
                .alignment,
                performanceTime: .now
            )
        }
        mergeWorkItem = workItem
        DispatchQueue.main.asyncAfter(
            deadline: .now() + GridDragConfiguration.mergeActivationDelay(for: target),
            execute: workItem
        )
        return nil
    }

    func canDrop(on target: GridItem) -> Bool {
        isDragging && draggedItemId != nil && draggedItemId != target.id
    }

    func canDrop(onBlankPage pageIndex: Int) -> Bool {
        isDragging && draggedItemId != nil && pageIndex >= 0
    }

    func enteredBlankPage(_ pageIndex: Int) {
        guard canDrop(onBlankPage: pageIndex) else { return }
        cancelTargetExitExpiry()
        cancelMergePreview()
        hoveredTargetId = nil
        lastValidTarget = nil
        lastValidPageIndex = pageIndex
        setPhase(.reordering)
    }

    func exitedBlankPage(_ pageIndex: Int) {
        guard lastValidPageIndex == pageIndex else { return }
        scheduleTargetExitExpiry {
            guard self.lastValidPageIndex == pageIndex else { return }
            self.lastValidPageIndex = nil
        }
    }

    func resolvePageDrop(on pageIndex: Int) -> String? {
        guard let draggedItemId,
              lastValidPageIndex == pageIndex else { return nil }
        return draggedItemId
    }

    func prepareForPageTransition() {
        cancelMergePreview()
        cancelTargetExitExpiry()
        hoveredTargetId = nil
        lastValidTarget = nil
        lastValidPageIndex = nil
        setPhase(.reordering)
    }

    func resolveDrop(
        on target: GridItem,
        location: CGPoint,
        mergeZone: CGRect
    ) -> (itemId: String, action: GridDropAction)? {
        guard let draggedItemId,
              draggedItemId != target.id,
              hoveredTargetId == target.id || lastValidTarget?.id == target.id else {
            return nil
        }

        let action = GridDropPolicy.action(
            draggedItemIsApp: draggedItemIsApp,
            target: target,
            location: location,
            mergeZone: mergeZone,
            mergePreviewActive: mergeTargetId == target.id
        )
        return (draggedItemId, action)
    }

    func exited(_ target: GridItem) {
        guard hoveredTargetId == target.id else { return }
        cancelMergePreview()
        hoveredTargetId = nil
        setPhase(.reordering)
        scheduleTargetExitExpiry {
            guard self.hoveredTargetId == nil,
                  self.lastValidTarget?.id == target.id else { return }
            self.lastValidTarget = nil
        }
    }

    func finish(committed: Bool = false) {
        let cancellation = committed ? nil : cancellationHandler
        cancelMergePreview()
        cancelTargetExitExpiry()
        draggedItemId = nil
        draggedItemIsApp = false
        sourcePageIndex = nil
        cancellationHandler = nil
        fallbackDropHandler = nil
        fallbackPageDropHandler = nil
        isDragging = false
        phase = .idle
        hoveredTargetId = nil
        lastValidTarget = nil
        lastValidPageIndex = nil
        if let mouseUpMonitor {
            NSEvent.removeMonitor(mouseUpMonitor)
            self.mouseUpMonitor = nil
        }
        cancellation?()
    }

    private func cancelMergePreview() {
        cancelMergeCandidate()
    }

    private func cancelMergeCandidate() {
        guard mergeWorkItem != nil || mergeCandidateId != nil || mergeTargetId != nil else { return }
        mergeWorkItem?.cancel()
        mergeWorkItem = nil
        mergeCandidateId = nil
        if mergeTargetId != nil {
            mergeTargetId = nil
        }
    }

    private func setPhase(_ next: GridDragPhase) {
        guard phase != next else { return }
        phase = next
    }

    private func scheduleTargetExitExpiry(_ action: @escaping () -> Void) {
        cancelTargetExitExpiry()
        let workItem = DispatchWorkItem(block: action)
        targetExitWorkItem = workItem
        DispatchQueue.main.asyncAfter(
            deadline: .now() + GridDragConfiguration.targetExitGrace,
            execute: workItem
        )
    }

    private func cancelTargetExitExpiry() {
        targetExitWorkItem?.cancel()
        targetExitWorkItem = nil
    }

    private func installMouseUpMonitor() {
        if let mouseUpMonitor {
            NSEvent.removeMonitor(mouseUpMonitor)
        }
        mouseUpMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { [weak self] event in
            DispatchQueue.main.async {
                self?.finishFromMouseUpIfNeeded()
            }
            return event
        }
    }

    /// SwiftUI can remove the hovered drop view while its slot animates. In
    /// that case `performDrop` is occasionally skipped even though the user
    /// released over a valid item. Commit the last valid target instead of
    /// treating that release as a cancelled drag and restoring the baseline.
    private func finishFromMouseUpIfNeeded() {
        guard isDragging else { return }
        if commitLastValidDropIfPossible() {
            return
        }
        finish()
    }

    @discardableResult
    func commitLastValidDropIfPossible() -> Bool {
        guard let draggedItemId else { return false }

        if let lastValidTarget,
           lastValidTarget.id != draggedItemId,
           let fallbackDropHandler {
            let action: GridDropAction = mergeTargetId == lastValidTarget.id
                ? .mergeIntoFolder
                : .reorder
            finish(committed: true)
            fallbackDropHandler(draggedItemId, lastValidTarget, action)
            return true
        }

        if let lastValidPageIndex,
           let fallbackPageDropHandler {
            finish(committed: true)
            fallbackPageDropHandler(draggedItemId, lastValidPageIndex)
            return true
        }

        return false
    }
}
