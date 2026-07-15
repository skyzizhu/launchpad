//
//  AppIconView.swift
//  OrbitPad
//
//  A single icon + label cell. Handles clicks, drag, context menu and the
//  edit-mode wiggle / X badge.
//

import AppKit
import SwiftUI

struct AppIconView: View {
    let item: GridItem
    let geometry: GridGeometry
    let isEditing: Bool
    let isSelected: Bool
    let phase: Double                  // wiggle phase
    let isDropTarget: Bool
    let isFolderMergeCandidate: Bool
    let isFolderMergeTarget: Bool
    let isOpening: Bool
    let animationIndex: Int
    let overlayPhase: LaunchpadOverlayPhase
    let launchPhase: LaunchpadIconLaunchPhase
    let launchingItemId: String?
    let folderHeroNamespace: Namespace.ID
    var onClick: () -> Void
    var onOpen: () -> Void
    var onShowInFinder: () -> Void
    var onRemove: () -> Void
    var onDeleteRequest: () -> Void
    var onBeginEditing: () -> Void
    var onPointerDown: () -> Void
    var onContext: (NSPoint) -> Void

    @EnvironmentObject private var icons: IconCache
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        VStack(spacing: 6) {
            iconContainer
                .scaleEffect(iconPressScale * dropTargetScale)
                .onTapGesture(perform: onClick)
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.35)
                        .onEnded { _ in onBeginEditing() }
                )

            Text(item.displayName)
                .font(.system(size: 14))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 1, y: 1)
                .lineLimit(1)
                .frame(maxWidth: geometry.labelWidth)
                .truncationMode(.middle)
        }
        .frame(width: geometry.cellWidth)
        .opacity(cellOpacity)
        .animation(LaunchpadAnimation.launchPressAnimation, value: launchPhase)
        .animation(LaunchpadAnimation.launchFadeAnimation.delay(launchFadeDelay), value: launchPhase)
        .wiggle(active: isEditing, phase: phase)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(cellHighlightColor)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(
                    Color.white.opacity(
                        isFolderMergeTarget ? 0.34 : (isFolderMergeCandidate ? 0.18 : 0)
                    ),
                    lineWidth: 1.2
                )
        }
        .animation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.16), value: isDropTarget)
        .animation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.16), value: isFolderMergeCandidate)
        .animation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.16), value: isFolderMergeTarget)
        .contextMenu {
            Button(settings.text(.open), action: onOpen)
            if item.app != nil {
                Button(settings.text(.showInFinder), action: onShowInFinder)
                Button(settings.text(.removeFromOrbitPad), action: onRemove)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: settings.text(.rearrange)) {
            onBeginEditing()
        }
    }

    private var isLaunchingItem: Bool {
        launchingItemId == item.id
    }

    private var iconPressScale: CGFloat {
        if isOpening {
            return 1.0
        }

        guard isLaunchingItem else {
            return 1.0
        }

        switch launchPhase {
        case .pressing:
            return LaunchpadAnimation.reduceMotion ? 1.0 : 0.95
        case .released:
            return LaunchpadAnimation.reduceMotion ? 1.0 : 1.03
        case .fading:
            return LaunchpadAnimation.reduceMotion ? 1.0 : 1.04
        case .idle:
            return 1.0
        }
    }

    private var dropTargetScale: CGFloat {
        if isFolderMergeTarget { return 1.08 }
        if isFolderMergeCandidate { return 1.04 }
        if isDropTarget { return 1.02 }
        return 1
    }

    private var cellHighlightColor: Color {
        if isFolderMergeTarget { return Color.white.opacity(0.16) }
        if isFolderMergeCandidate { return Color.white.opacity(0.10) }
        if isDropTarget { return Color.white.opacity(0.07) }
        if isSelected { return Color.white.opacity(0.12) }
        return .clear
    }

    private var cellOpacity: Double {
        if launchPhase.hidesSecondaryChrome {
            if isLaunchingItem {
                return launchPhase == .fading ? 0 : 1
            }
            return 0
        }

        // The folder cell that is morphing into the expanded panel should be
        // fully invisible — the panel IS its grown-up form, so we never want
        // the original cell visible at the same time.
        if isOpening { return 0 }

        return 1.0
    }

    private var launchFadeDelay: TimeInterval {
        isLaunchingItem ? 0.04 : 0
    }

    // MARK: - Subviews

    private var showsDeleteBadge: Bool {
        guard isEditing, let app = item.app else { return false }
        return !app.isSystemApp
    }

    private var iconContainer: some View {
        ZStack(alignment: .topTrailing) {
            iconImage
                .frame(width: geometry.iconSize, height: geometry.iconSize)
                .shadow(color: .black.opacity(0.32), radius: 3, y: 2)

            if showsDeleteBadge {
                Button(action: onDeleteRequest) {
                    ZStack {
                        Circle()
                            .fill(Color(red: 0.95, green: 0.12, blue: 0.10))
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 24, height: 24)
                    .shadow(color: .black.opacity(0.38), radius: 2, y: 1)
                }
                .buttonStyle(.plain)
                .offset(x: 8, y: -8)
                .transition(.scale(scale: 0.74).combined(with: .opacity))
                .accessibilityLabel(settings.text(.moveToTrash))
            }
        }
        .frame(width: geometry.iconSize, height: geometry.iconSize)
        .animation(.easeOut(duration: 0.12), value: showsDeleteBadge)
    }

    @ViewBuilder
    private var iconImage: some View {
        switch item {
        case .app(let app):
            Image(nsImage: icons.appIcon(for: app))
                .resizable()
                .scaledToFit()
        case .folder(let folder):
            if isOpening {
                Color.clear
                    .frame(width: geometry.iconSize, height: geometry.iconSize)
            } else {
                FolderHeroIconView(
                    folder: folder,
                    size: geometry.iconSize,
                    namespace: folderHeroNamespace
                )
            }
        }
    }

    // MARK: - Accessibility

    private var accessibilityLabel: String {
        switch item {
        case .app(let app): return app.displayName
        case .folder(let folder):
            return settings.format(.folderAccessibility, folder.name, folder.children.count)
        }
    }

    private var accessibilityHint: String {
        item.isFolder
            ? settings.text(.folderHint)
            : settings.format(.appHint, item.displayName)
    }
}

private struct FolderHeroIconView: View {
    let folder: FolderItem
    let size: CGFloat
    let namespace: Namespace.ID

    var body: some View {
        let inset = size * (6.0 / 128.0)
        let padding = size * (16.0 / 128.0)
        let baseEdge = size - inset * 2
        let previewSize = baseEdge - padding * 2

        ZStack {
            RoundedRectangle(cornerRadius: size * (26.0 / 128.0), style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.55))
                .overlay {
                    RoundedRectangle(cornerRadius: size * (26.0 / 128.0), style: .continuous)
                        .stroke(Color.white.opacity(0.15), lineWidth: max(0.8, size / 86))
                }
                .padding(inset)
                .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
                .matchedGeometryEffect(
                    id: FolderHeroElement.panel(folder.id),
                    in: namespace,
                    properties: .frame,
                    anchor: .center,
                    isSource: true
                )

            FolderPreviewGridView(apps: Array(folder.children.prefix(9)), size: previewSize)
                .matchedGeometryEffect(
                    id: FolderHeroElement.preview(folder.id),
                    in: namespace,
                    properties: .frame,
                    anchor: .center,
                    isSource: true
                )
        }
        .frame(width: size, height: size)
    }
}

struct FolderPreviewGridView: View {
    let apps: [AppItem]
    let size: CGFloat

    private var columnCount: Int {
        apps.count <= 1 ? 1 : (apps.count <= 4 ? 2 : 3)
    }

    var body: some View {
        let gap = size * (6.0 / 96.0)
        let columns = CGFloat(columnCount)
        let cell = (size - gap * CGFloat(max(0, columnCount - 1))) / columns
        let rows = max(1, Int(ceil(Double(apps.count) / Double(columnCount))))
        let gridHeight = CGFloat(rows) * cell + CGFloat(max(0, rows - 1)) * gap

        VStack(spacing: gap) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<columnCount, id: \.self) { column in
                        let index = row * columnCount + column
                        if index < apps.count {
                            Image(nsImage: IconCache.shared.previewIcon(for: apps[index]))
                                .resizable()
                                .scaledToFit()
                                .frame(width: cell, height: cell)
                                .clipShape(RoundedRectangle(cornerRadius: cell * 0.22, style: .continuous))
                        } else {
                            Color.clear.frame(width: cell, height: cell)
                        }
                    }
                }
            }
        }
        .frame(width: size, height: gridHeight)
    }
}
