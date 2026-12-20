//
//  PageGridView.swift
//  OrbitPad
//
//  Renders one page of icons as a centered grid using the resolved geometry.
//

import AppKit
import SwiftUI

extension GridGeometry {
    var gridColumns: [SwiftUI.GridItem] {
        Array(repeating: SwiftUI.GridItem(.fixed(cellWidth), spacing: interitemSpacing), count: columns)
    }
}

struct PageGridView: View, Equatable {
    let drag: GridDragAppearance
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let page: Page
    let geometry: GridGeometry
    let language: AppSettings.Language
    let isEditing: Bool
    let selection: IndexPath?
    let section: Int
    var continuous = false
    let launchPhase: LaunchpadIconLaunchPhase
    let launchingItemId: String?
    var onItemTap: (GridItem) -> Void
    var onItemShowInFinder: (GridItem) -> Void
    var onItemRemove: (GridItem) -> Void
    var onItemDeleteRequest: (GridItem) -> Void
    var onBeginEditing: () -> Void
    static func == (lhs: PageGridView, rhs: PageGridView) -> Bool {
        lhs.drag == rhs.drag
            && lhs.page == rhs.page
            && lhs.geometry == rhs.geometry
            && lhs.language == rhs.language
            && lhs.isEditing == rhs.isEditing
            && lhs.selection == rhs.selection
            && lhs.section == rhs.section
            && lhs.continuous == rhs.continuous
            && lhs.launchPhase == rhs.launchPhase
            && lhs.launchingItemId == rhs.launchingItemId
    }

    var body: some View {
        let fullGridHeight = geometry.fullPageGridHeight

        return LazyVGrid(columns: geometry.gridColumns, spacing: geometry.lineSpacing) {
            ForEach(Array(page.items.enumerated()), id: \.element.id) { index, item in
                if item.isVacant {
                    Color.clear.frame(width: geometry.cellWidth, height: geometry.itemHeight)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                } else {
                    AppIconView(
                        item: item,
                        geometry: geometry,
                        // Slot movement is substantially smoother when the edit
                        // jiggle is paused for the duration of an active drag.
                        // It resumes as soon as the pointer is released.
                        isEditing: isEditing && drag.itemID == nil,
                        isSelected: (selection == IndexPath(item: index, section: section)),
                        phase: Double(index % 5) * 0.31,
                        isDropTarget: drag.candidateID == item.id,
                        isFolderMergeCandidate: drag.candidateID == item.id && !drag.armed,
                        isFolderMergeTarget: drag.candidateID == item.id && drag.armed,
                        launchPhase: launchPhase,
                        launchingItemId: launchingItemId,
                        onClick: { onItemTap(item) },
                        onShowInFinder: { onItemShowInFinder(item) },
                        onRemove: { onItemRemove(item) },
                        onDeleteRequest: { onItemDeleteRequest(item) },
                        onBeginEditing: onBeginEditing
                    )
                    .equatable()
                    .opacity(drag.itemID == item.id ? 0 : 1)
                    .transaction { transaction in
                        if drag.itemID == item.id { transaction.animation = nil }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(
                        continuous ? item.displayName : settings.format(.gridItemAccessibility, index + 1, section + 1)
                    )
                }
            }
        }
        .padding(.horizontal, geometry.horizontalInset)
        .padding(.top, geometry.topInset)
        .padding(.bottom, geometry.bottomInset)
        .frame(height: continuous ? nil : fullGridHeight, alignment: .top)
        .frame(maxWidth: .infinity, maxHeight: continuous ? nil : .infinity, alignment: .center)
        // Keep slot motion local to the grid. Animating the view-model mutation
        // from OrbitPadRootView also animated the pager and every surrounding
        // layer, which made reorder previews feel heavy and occasionally hitch.
        .animation(reduceMotion ? nil : GridDragConfiguration.reorderAnimation, value: page.items.map(\.id))
    }
}

enum GridDropAction: Equatable {
    case reorder
    case mergeIntoFolder
}

enum GridDragConfiguration {
    static var reorderAnimation: Animation {
        LaunchpadAnimation.reduceMotion ? .easeOut(duration: 0.1) : .smooth(duration: 0.22)
    }
}

enum GridDropPolicy {
    /// The original slot determines insertion, while the visible neighbor
    /// determines merging. A gap can recover its neighbor on a deliberate hold.
    static func destination(moving: GridItem, original: GridItem, visible: GridItem,
                            point: CGPoint, zone: CGRect, previous: GridDragDestination,
                            scrolling: Bool, releasing: Bool = false) -> GridDragDestination {
        let candidate = visible.id == moving.id ? original : visible
        let hover = GridDragDestination.hover(candidate.id, insertion: original.id, folder: candidate.isFolder)
        // Keep the same boundary on mouse-up so a visible preview always wins.
        let tolerance = previous == hover ? zone.width * 0.07 : 0
        let action = action(draggedItemIsApp: moving.app != nil, target: candidate, location: point,
                            mergeZone: zone.insetBy(dx: -tolerance, dy: -tolerance),
                            mergePreviewActive: !scrolling && candidate.id != moving.id)
        if action == .mergeIntoFolder {
            // A direct drop on the core of a visible app is intentional. In
            // the surrounding band, wait for the folder preview. Never turn
            // a reorder vacancy into an instant merge with a displaced app.
            if releasing, visible.id != moving.id,
               hypot(point.x - zone.midX, point.y - zone.midY) <= zone.width * 0.32 {
                return .merge(candidate.id)
            }
            return hover
        }
        return original.id == moving.id ? .origin : .reorder(original.id)
    }

    static func action(
        draggedItemIsApp: Bool,
        target: GridItem,
        location: CGPoint,
        mergeZone: CGRect,
        mergePreviewActive: Bool
    ) -> GridDropAction {
        let targetCanAcceptApp = !target.isVacant && target.folder?.isFull != true
        let shouldMerge = draggedItemIsApp
            && targetCanAcceptApp
            && mergeZone.contains(location)
            && mergePreviewActive
        return shouldMerge ? .mergeIntoFolder : .reorder
    }
}

/// Pages crossed during a flick only need artwork, badges and titles. Reuse the
/// precise drag geometry without building gesture handlers or a lazy grid.
struct PagePreview: View, Equatable {
    let page: Page
    let geometry: GridGeometry
    let hiddenID: String?
    let isEditing: Bool
    @Environment(\.newAppIDs) private var newAppIDs

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.page == rhs.page && lhs.geometry == rhs.geometry && lhs.hiddenID == rhs.hiddenID
            && lhs.isEditing == rhs.isEditing
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(page.items.indices, id: \.self) { index in
                let item = page.items[index]
                if !item.isVacant, item.id != hiddenID {
                    let point = geometry.iconCenter(index)
                    let size = geometry.iconSize
                    VStack(spacing: geometry.labelSpacing) {
                        GridIconImage(item: item, size: size, reportsFrame: false)
                            .frame(width: size, height: size)
                            .shadow(color: .black.opacity(0.32), radius: 3, y: 2)
                            .overlay(alignment: .topTrailing) {
                                if !isEditing {
                                    GridIconBadge(item: item, isNew: item.isNew(in: newAppIDs))
                                }
                            }
                        GridIconTitle(name: item.displayName, geometry: geometry)
                            .frame(width: geometry.labelWidth, height: geometry.labelHeight)
                    }
                    .frame(width: geometry.cellWidth)
                    .offset(x: point.x - geometry.cellWidth / 2, y: point.y - size / 2)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
