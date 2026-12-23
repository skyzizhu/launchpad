//
//  AppIconView.swift
//  OrbitPad
//
//  A single icon + label cell. Handles clicks, drag, context menu and the
//  edit-mode wiggle / X badge.
//

import AppKit
import SwiftUI

extension EnvironmentValues {
    @Entry var presentedFolderID: UUID?
}

/// A faint fill alone can disappear over light wallpaper or a tinted glass panel.
struct GridSelectionHighlight: View {
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let width: CGFloat = contrast == .increased ? 3 : 2
        shape.fill(Color.accentColor.opacity(0.22))
            .overlay { shape.strokeBorder(.white.opacity(0.8), lineWidth: width + 1) }
            .overlay { shape.strokeBorder(Color.accentColor, lineWidth: width) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Exclude the transparent margins and shadow around macOS icon artwork.
struct LaunchIconShape: Shape {
    static let artworkRatio: CGFloat = 104.0 / 128.0
    static let cornerRatio: CGFloat = 22.0 / 104.0

    func path(in rect: CGRect) -> Path {
        let edge = min(rect.width, rect.height)
        let artwork = edge * Self.artworkRatio
        let inset = (edge - artwork) / 2
        return RoundedRectangle(cornerRadius: artwork * Self.cornerRatio, style: .continuous)
            .path(in: rect.insetBy(dx: inset, dy: inset))
    }
}

extension EnvironmentValues {
    @Entry var landingAppID: String?
}

struct AppIconView: View, Equatable {
    let item: GridItem
    let geometry: GridGeometry
    let isEditing: Bool
    let isSelected: Bool
    let phase: Double                  // wiggle phase
    let isDropTarget: Bool
    let isFolderMergeCandidate: Bool
    let isFolderMergeTarget: Bool
    let launchPhase: LaunchpadIconLaunchPhase
    let launchingItemId: String?
    var onClick: () -> Void
    var onShowInFinder: () -> Void
    var onRemove: () -> Void
    var onDeleteRequest: () -> Void
    var onBeginEditing: () -> Void

    @Environment(\.presentedFolderID) private var presentedFolderID
    @Environment(\.launcherMaterial) private var material
    @Environment(\.newAppIDs) private var newAppIDs
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var settings: AppSettings

    // Only the previous and current targets need new hover artwork.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.item == rhs.item && lhs.geometry == rhs.geometry
            && lhs.isEditing == rhs.isEditing && lhs.isSelected == rhs.isSelected
            && (!lhs.isEditing || lhs.phase == rhs.phase)
            && lhs.isDropTarget == rhs.isDropTarget
            && lhs.isFolderMergeCandidate == rhs.isFolderMergeCandidate
            && lhs.isFolderMergeTarget == rhs.isFolderMergeTarget
            && lhs.launchPhase == rhs.launchPhase && lhs.launchingItemId == rhs.launchingItemId
    }

    private var cell: some View {
        VStack(spacing: geometry.labelSpacing) {
            iconContainer
                // Keep the registered frame alive, but hand sole visual
                // ownership to the expanded grid until it lands back here.
                .opacity(item.folder.map { $0.id == presentedFolderID } == true ? 0 : 1)
                .contentShape(LaunchIconShape())
                // A long press consumes the entire click, including mouse-up.
                .gesture(
                    LongPressGesture(minimumDuration: 0.35)
                        .exclusively(before: TapGesture())
                        .onEnded { gesture in
                            switch gesture {
                            case .first: onBeginEditing()
                            case .second: onClick()
                            }
                        }
                )
                .scaleEffect(iconPressScale * dropTargetScale)
                // The badge extends beyond the icon's artwork hit shape. Keep
                // its button outside both the launch and long-press gestures.
                .overlay(alignment: .topTrailing) {
                    if showsDeleteBadge { deleteButton }
                }
                .animation(.easeOut(duration: 0.12), value: showsDeleteBadge)

            GridIconTitle(name: item.displayName, geometry: geometry)
                // Attach the tap to the rendered text before expanding its slot.
                .contentShape(Rectangle())
                .onTapGesture(perform: onClick)
                .frame(width: geometry.labelWidth, height: geometry.labelHeight)
        }
        .frame(width: geometry.cellWidth)
        .animation(LaunchpadAnimation.launchPressAnimation, value: launchPhase)
        .wiggle(active: isEditing, phase: phase)
        .padding(.vertical, geometry.verticalPadding)
        .contentShape(Rectangle())
        .background { if isSelected { GridSelectionHighlight() } }
        .animation(dropAnimation, value: isDropTarget)
        .animation(dropAnimation, value: isFolderMergeCandidate)
        .animation(dropAnimation, value: isFolderMergeTarget)
    }

    var body: some View {
        cell
            .help(item.displayName)
            .contextMenu {
                Button(settings.text(item.app?.isLauncher == true ? .dismissLauncher : .open), action: onClick)
                if let app = item.app {
                    AppShortcutActions(app: app)
                    Button(settings.text(.showInFinder), action: onShowInFinder)
                    Button(settings.text(.removeFromOrbitPad), action: onRemove)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenName)
            .accessibilityHint(accessibilityHint)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { onClick() }
            .accessibilityActions {
                if let app = item.app { AppShortcutActions(app: app) }
                if showsDeleteBadge {
                    Button(settings.text(.moveToTrash), action: onDeleteRequest)
                }
            }
            .accessibilityAction(named: settings.text(.rearrange)) {
                onBeginEditing()
            }
    }

    private var dropAnimation: Animation? {
        reduceMotion ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.16)
    }

    private var iconPressScale: CGFloat {
        guard !reduceMotion, launchingItemId == item.id else {
            return 1.0
        }

        switch launchPhase {
        case .pressing:
            return 0.95
        case .released:
            return 1.03
        case .idle:
            return 1.0
        }
    }

    private var dropTargetScale: CGFloat {
        if reduceMotion { return 1 }
        if isFolderMergeTarget { return 1.08 }
        if isFolderMergeCandidate { return 1.04 }
        if isDropTarget { return 1.02 }
        return 1
    }

    // MARK: - Subviews

    private var isNew: Bool { item.isNew(in: newAppIDs) }

    private var showsDeleteBadge: Bool {
        guard isEditing, let app = item.app else { return false }
        return app.canMoveToTrash
    }

    private var deleteButton: some View {
        Button(action: onDeleteRequest) {
            ZStack {
                Circle()
                    .fill(Color(red: 0.95, green: 0.12, blue: 0.10))
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 24, height: 24)
            .contentShape(Circle())
            .shadow(color: .black.opacity(0.38), radius: 2, y: 1)
        }
        .buttonStyle(.plain)
        .offset(x: 4, y: -4)
        .transition(reduceMotion ? .opacity : .scale(scale: 0.74).combined(with: .opacity))
        .accessibilityLabel(settings.text(.moveToTrash))
    }

    private var iconContainer: some View {
        let size = geometry.iconSize
        let edge = size * LaunchIconShape.artworkRatio
        let forming = isFolderMergeTarget && item.app != nil
        let preview = FolderThumbnailLayout(bounds: CGRect(x: 0, y: 0, width: edge, height: edge), count: 2)
        return ZStack(alignment: .topTrailing) {
            GridIconImage(item: item, size: size)
                .frame(width: geometry.iconSize, height: geometry.iconSize)
                .shadow(color: .black.opacity(0.32), radius: 3, y: 2)
                .scaleEffect(forming ? preview.edge / size : 1)
                .offset(x: forming ? preview.center(0).x - edge / 2 : 0)

            if !isEditing && !forming {
                GridIconBadge(item: item, isNew: isNew)
            }
        }
        .frame(width: geometry.iconSize, height: geometry.iconSize)
        .background {
            if isDropTarget {
                let shape = RoundedRectangle(cornerRadius: edge * LaunchIconShape.cornerRatio, style: .continuous)
                ZStack {
                    if material == .liquid && forming {
                        LauncherGlass(shape: shape, surface: .folder)
                    } else if material == .frosted || !item.isFolder {
                        shape.fill(Color(nsColor: .controlBackgroundColor).opacity(forming ? 0.65 : 0.24))
                    }
                    shape.strokeBorder(Color.primary.opacity(isFolderMergeTarget ? 0.46 : 0.22), lineWidth: 1.5)
                }
                .frame(width: edge + 6, height: edge + 6)
                .transition(.opacity)
            }
        }
    }

    // MARK: - Accessibility

    private var spokenName: String {
        isNew ? settings.text(.newlyInstalled) + ", " + accessibilityLabel : accessibilityLabel
    }

    private var accessibilityLabel: String {
        switch item {
        case .app(let app): return app.displayName
        case .folder(let folder):
            return settings.format(.folderAccessibility, folder.name, folder.children.count { !$0.isHidden })
        }
    }

    private var accessibilityHint: String {
        if item.app?.isLauncher == true { return settings.text(.dismissLauncher) }
        return item.isFolder
            ? settings.text(.folderHint)
            : settings.format(.appHint, item.displayName)
    }
}

extension GridItem {
    func isNew(in newAppIDs: Set<String>) -> Bool {
        switch self {
        case .app(let app): return newAppIDs.contains(app.id)
        case .folder(let folder): return folder.children.contains { newAppIDs.contains($0.id) }
        }
    }
}

struct GridIconTitle: View {
    let name: String
    let geometry: GridGeometry

    var body: some View {
        Text(name)
            .font(.system(size: geometry.iconSize < 60 ? 12 : 14, weight: .medium))
            .modifier(LauncherGlassCaption())
            .lineLimit(1)
            .minimumScaleFactor(0.86)
            .truncationMode(.middle)
    }
}

struct GridIconImage: View {
    let item: GridItem
    let size: CGFloat
    var reportsFrame = true
    @EnvironmentObject private var icons: IconCache

    var body: some View {
        switch item {
        case .app(let app):
            Image(nsImage: icons.appIcon(for: app)).resizable().scaledToFit()
        case .folder(let folder):
            FolderHeroIconView(folder: folder, size: size, reportsFrame: reportsFrame)
        }
    }
}

struct FolderHeroIconView: View {
    let folder: FolderItem
    let size: CGFloat
    var reportsFrame: Bool = true
    @Environment(\.folderFrameStore) private var frameStore
    @Environment(\.launcherMaterial) private var material

    var body: some View {
        let baseEdge = size * LaunchIconShape.artworkRatio
        let shape = RoundedRectangle(cornerRadius: baseEdge * LaunchIconShape.cornerRatio, style: .continuous)

        ZStack {
            Group {
                if material == .liquid {
                    LauncherGlass(shape: shape, surface: .folder)
                } else {
                    shape.fill(Color(nsColor: .controlBackgroundColor).opacity(0.55))
                        .overlay { shape.strokeBorder(.white.opacity(0.15), lineWidth: max(0.8, size / 86)) }
                }
            }
            .frame(width: baseEdge, height: baseEdge)
            .onGeometryChange(for: CGRect.self) { proxy in
                reportsFrame ? proxy.frame(in: .named(FolderHeroCoordinateSpace.name)) : .zero
            } action: { rect in
                if reportsFrame { frameStore?.values[folder.id] = rect }
            }
            .onDisappear { if reportsFrame { frameStore?.values[folder.id] = nil } }

            FolderPreviewGridView(apps: Array(folder.children.prefix(9)), size: baseEdge)
        }
        .frame(width: size, height: size)
    }
}

struct FolderThumbnailLayout {
    let bounds: CGRect
    let count: Int

    var columns: Int { count <= 1 ? 1 : (count <= 4 ? 2 : 3) }
    private var rows: Int { max(1, (min(count, 9) + columns - 1) / columns) }
    private var size: CGFloat { bounds.width * 84 / 116 }
    private var gap: CGFloat { size / 16 }
    var edge: CGFloat { (size - gap * CGFloat(columns - 1)) / CGFloat(columns) }

    func center(_ index: Int) -> CGPoint {
        let pitch = edge + gap
        return CGPoint(x: bounds.midX + (CGFloat(index % columns) - CGFloat(columns - 1) / 2) * pitch,
                       y: bounds.midY + (CGFloat(index / columns) - CGFloat(rows - 1) / 2) * pitch)
    }
}

struct FolderPreviewGridView: View {
    @EnvironmentObject private var icons: IconCache
    @Environment(\.landingAppID) private var landingAppID
    let apps: [AppItem]
    let size: CGFloat

    var body: some View {
        let layout = FolderThumbnailLayout(bounds: CGRect(x: 0, y: 0, width: size, height: size), count: apps.count)
        ZStack {
            ForEach(Array(apps.enumerated()), id: \.element.id) { index, app in
                Image(nsImage: icons.appIcon(for: app))
                    .resizable()
                    .scaledToFit()
                    .frame(width: layout.edge, height: layout.edge)
                    .position(layout.center(index))
                    .opacity(landingAppID == app.id ? 0 : 1)
                    .transaction { if landingAppID == app.id { $0.animation = nil } }
            }
        }
        .frame(width: size, height: size)
    }
}
