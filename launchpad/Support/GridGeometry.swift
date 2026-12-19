import AppKit

/// AppKit supplies the usable rectangle in global coordinates, already excluding
/// the menu bar, camera housing and the Dock on its actual edge.
enum LauncherLayout {
    static func frame(on screen: NSScreen) -> CGRect {
        frame(screen: screen.frame, visible: screen.visibleFrame)
    }

    static func frame(screen: CGRect, visible: CGRect) -> CGRect {
        let usable = visible.intersection(screen)
        guard !usable.isEmpty else { return .zero }

        // Interpolate from equal margins on square displays to 1/8 and 1/10
        // on displays at least 3:2. Keep the orientation of the physical display.
        let aspect = screen.width / screen.height
        let weight = min(1, (max(aspect, 1 / aspect) - 1) / 0.5)
        let longMargin: CGFloat = 1 / 8
        let shortMargin: CGFloat = 1 / 10
        let midpoint = (longMargin + shortMargin) / 2
        let bias = (aspect >= 1 ? weight : -weight) * (longMargin - midpoint)
        // Icon preferences only change the grid inside this fixed panel.
        let dx = (usable.width * (midpoint + bias)).rounded()
        let dy = (usable.height * (midpoint - bias)).rounded()
        return usable.insetBy(dx: dx, dy: dy)
    }

    static let panelCornerRadius: CGFloat = 32
    static let searchHeight: CGFloat = 38
    static let searchGridSpacing: CGFloat = 8
    static let pageControlHeight: CGFloat = 30

    static func verticalPadding(for height: CGFloat) -> CGFloat {
        min(32, height * 0.035)
    }

    static func gridTop(for height: CGFloat) -> CGFloat {
        verticalPadding(for: height) + searchHeight + searchGridSpacing
    }

    static func gridSize(in panel: CGSize) -> CGSize {
        // Keep space for the footer even during search or with only one page.
        let chrome = searchHeight + pageControlHeight + 2 * verticalPadding(for: panel.height)
        return CGSize(width: panel.width, height: max(0, panel.height - chrome))
    }
}

enum LauncherIconSize: String, CaseIterable, Identifiable {
    case small, medium, large

    var id: String { rawValue }

    static func preference(_ stored: String?) -> Self {
        stored.flatMap(Self.init(rawValue:)) ?? .medium
    }

    var scale: CGFloat {
        switch self {
        case .small: return 0.82
        case .medium: return 1
        case .large: return 1.16
        }
    }
}

/// Preserve 35 slots and their order when a display rotates. Vertical padding,
/// label height and icon spacing must match AppIconView and the empty drop slots.
struct GridGeometry: Equatable {
    let columns: Int
    let rows: Int
    let iconSize: CGFloat
    let cellWidth: CGFloat
    let interitemSpacing: CGFloat
    let lineSpacing: CGFloat
    let horizontalInset: CGFloat
    let topInset: CGFloat
    let verticalPadding: CGFloat
    let labelSpacing: CGFloat

    var capacity: Int { columns * rows }
    // Return the space saved below each icon to its row so the icon sizes,
    // row origins and total grid height stay fixed.
    private static let labelLift: CGFloat = 2
    var bottomInset: CGFloat { topInset + Self.labelLift }
    var labelWidth: CGFloat { max(1, cellWidth - 4) }
    var labelHeight: CGFloat { 18 }
    var itemHeight: CGFloat { iconSize + labelSpacing + labelHeight + 2 * verticalPadding }
    var fullPageGridHeight: CGFloat {
        topInset + bottomInset + CGFloat(rows) * itemHeight + CGFloat(rows - 1) * lineSpacing
    }

    static func resolve(forPanel size: CGSize, iconSize preference: LauncherIconSize = .medium) -> Self {
        let grid = LauncherLayout.gridSize(in: size)
        let portrait = size.height > size.width
        let columns = portrait ? 5 : 7
        let rows = portrait ? 7 : 5
        let width = max(1, grid.width)
        let height = max(1, grid.height)
        let columnPitch = min(240, width / (CGFloat(columns) + 0.5))
        let rowPitch = min(196, height / CGFloat(rows))
        let cellWidth = columnPitch * 0.88
        let gap = columnPitch - cellWidth
        // Grow into the whitespace within each slot, keeping row centers and
        // page capacity stable so hit testing and saved positions stay aligned.
        let basePadding = min(6, rowPitch * 0.035)
        let baseSpacing = min(6, rowPitch * 0.04)
        let baseLabelArea = 18 + 2 * basePadding + baseSpacing
        let medium = min(112, cellWidth * 0.84, rowPitch * 0.91 - baseLabelArea).rounded(.down)
        let padding = preference == .large ? basePadding * 0.4 : basePadding
        let reservedSpacing = preference == .large ? baseSpacing * 0.75 : baseSpacing
        let labelArea = 18 + 2 * padding + reservedSpacing
        let limit = min(128, cellWidth * 0.96, rowPitch * 0.97 - labelArea)
        let icon = max(1, min(medium * preference.scale, limit).rounded(.down))
        let rowGap = max(0, rowPitch - icon - labelArea)

        return Self(
            columns: columns, rows: rows, iconSize: icon, cellWidth: cellWidth,
            interitemSpacing: gap, lineSpacing: rowGap + labelLift,
            horizontalInset: (width - CGFloat(columns) * columnPitch + gap) / 2,
            topInset: max(0, (height - CGFloat(rows) * rowPitch + rowGap) / 2),
            verticalPadding: padding, labelSpacing: reservedSpacing - labelLift
        )
    }
}
