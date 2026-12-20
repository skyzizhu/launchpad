import AppKit
import SwiftUI

struct FolderPanelMetrics: Equatable {
    let size: CGSize
    let itemCount: Int
    private let iconPreference: LauncherIconSize
    private let homeIconSize: CGFloat

    init(size: CGSize, itemCount: Int, iconPreference: LauncherIconSize = .medium) {
        self.size = size
        self.itemCount = itemCount
        self.iconPreference = iconPreference
        homeIconSize = GridGeometry.resolve(forPanel: size, iconSize: iconPreference).iconSize
    }

    func shell(from sourceFrame: CGRect?, progress: CGFloat) -> FolderShell {
        let panel = panelRect
        let source: CGRect
        if let sourceFrame, !sourceFrame.isEmpty, !sourceFrame.isInfinite {
            source = sourceFrame
        } else {
            let edge = max(1, min(panel.width, panel.height) * 0.16)
            source = CGRect(x: panel.midX - edge / 2, y: panel.midY - edge / 2, width: edge, height: edge)
        }
        return FolderShell(source: source, destination: panel, radius: cornerRadius, progress: progress)
    }

    // Title height plus the gap to the folder.
    var titleArea: CGFloat { 56 }

    static let editSize: CGFloat = 32
    static let editGap: CGFloat = 8
    static let closeSize: CGFloat = 36
    var closeCenter: CGPoint {
        CGPoint(x: panelRect.minX + Self.closeSize / 2, y: titleCenter.y)
    }
    var titleCenter: CGPoint { CGPoint(x: panelRect.midX, y: max(20, panelRect.minY - 36)) }
    var titleRect: CGRect {
        CGRect(x: titleCenter.x - titleWidth / 2, y: titleCenter.y - 20, width: titleWidth, height: 40)
    }

    func nameBounds(for renderedSize: CGSize) -> CGRect {
        let rect = titleRect
        return rect.insetBy(dx: max(0, (rect.width - renderedSize.width) / 2),
                            dy: max(0, (rect.height - renderedSize.height) / 2))
    }

    var titleWidth: CGFloat {
        min(420, max(0, panelWidth - 2 * (Self.closeSize + 12)))
    }

    var columnCount: Int {
        min(maxColumns, max(1, itemCount))
    }

    var maxColumns: Int {
        let availableWidth = panelWidth - horizontalPadding * 2
        let fittingColumns = Int((availableWidth + columnSpacing) / (100 + columnSpacing))
        return max(1, min(8, fittingColumns))
    }

    var panelWidth: CGFloat {
        min(1_240, size.width * 0.84)
    }

    var panelHeight: CGFloat {
        let baseHeight = size.height * 0.25
        let contentHeight = verticalPadding * 2
            + CGFloat(rowCount) * itemHeight
            + CGFloat(max(0, rowCount - 1)) * rowSpacing
        return min(maximumHeight, max(baseHeight, contentHeight))
    }

    var cornerRadius: CGFloat { 28 }

    /// AppKit converts coordinates through the scroll view during attachment.
    /// A zero scale is non-invertible, even for an invisible prewarmed grid.
    func collapsedScale(from source: CGRect) -> CGFloat {
        guard !source.isEmpty, !source.isInfinite, panelWidth > 1, panelHeight > 1 else { return 1 }
        return max(0.01, min(1, source.width / panelWidth, source.height / panelHeight))
    }

    var horizontalPadding: CGFloat {
        min(48, panelWidth * 0.06)
    }

    var verticalPadding: CGFloat { min(34, size.height * 0.045) }

    var requiresScrolling: Bool {
        CGFloat(rowCount) * itemHeight + CGFloat(rowCount - 1) * rowSpacing > centeredGridHeight + 0.5
    }

    var pageGridHeight: CGFloat { max(0, centeredGridHeight - LauncherLayout.pageControlHeight) }

    var pageCapacity: Int {
        let rows = max(1, Int((pageGridHeight + rowSpacing) / (itemHeight + rowSpacing)))
        return rows * columnCount
    }

    var pageCount: Int { requiresScrolling ? max(1, (itemCount + pageCapacity - 1) / pageCapacity) : 1 }

    func pageRange(_ index: Int) -> Range<Int> {
        let capacity = requiresScrolling ? pageCapacity : itemCount
        let start = min(itemCount, max(0, index) * capacity)
        return start..<min(itemCount, start + capacity)
    }

    // Resolve just the slot under the initial press. During a reorder the
    // animated cells no longer need to report their frames back to the root.
    func dragSource(at point: CGPoint, children: [AppItem], page: Int,
                    vertical: Bool, offset: CGFloat, rtl: Bool) -> (app: AppItem, center: CGPoint)? {
        // A label can extend past the midpoint between two icon centers.
        // Pick the nearest *cell* first, then test its actual artwork or text.
        guard let index = dropIndex(at: point, page: page, vertical: vertical, offset: offset,
                                    rtl: rtl, keeping: nil, useCellCenter: true),
              children.indices.contains(index), !children[index].isHidden else { return nil }
        let center = iconCenter(at: index, vertical: vertical, offset: offset, rtl: rtl)
        let app = children[index]
        let dx = abs(point.x - center.x)
        let dy = point.y - center.y
        let half = iconSize / 2
        let rect = CGRect(x: center.x - half, y: center.y - half, width: iconSize, height: iconSize)
        if !LaunchIconShape().path(in: rect).contains(point) {
            guard (half + 5...half + 5 + Self.labelHeight).contains(dy) else { return nil }
            let font = NSFont.systemFont(ofSize: labelSize)
            let width = (app.displayName as NSString).size(withAttributes: [.font: font]).width.rounded(.up)
            guard dx <= min(itemWidth, width) / 2 else { return nil }
        }
        return (app, center)
    }

    // Use fixed slots for the entire drag, independent of animated cell frames.
    func iconCenter(at index: Int, vertical: Bool, offset: CGFloat, rtl: Bool) -> CGPoint {
        let paged = requiresScrolling && !vertical
        let local = paged ? index % pageCapacity : index
        let col = CGFloat(local % columnCount) - CGFloat(columnCount - 1) / 2
        let content = CGFloat(rowCount) * itemHeight + CGFloat(rowCount - 1) * rowSpacing
        let inset = requiresScrolling ? verticalPadding : (panelHeight - content) / 2
        return CGPoint(x: panelRect.midX + (rtl ? -col : col) * (itemWidth + columnSpacing),
                       y: panelRect.minY + inset + itemHeight / 2 - Self.iconCenterOffset
                          + CGFloat(local / columnCount) * (itemHeight + rowSpacing)
                          - (vertical && requiresScrolling ? offset : 0))
    }

    func dropIndex(at point: CGPoint, page: Int, vertical: Bool, offset: CGFloat,
                   rtl: Bool, keeping previous: Int?, useCellCenter: Bool = false) -> Int? {
        let range = vertical ? 0..<itemCount : pageRange(page)
        guard !range.isEmpty, panelRect.contains(point) else { return nil }
        let origin = iconCenter(at: range.lowerBound, vertical: vertical, offset: offset, rtl: rtl)
        let x = (point.x - origin.x) * (rtl ? -1 : 1) / (itemWidth + columnSpacing)
        let y = (point.y - origin.y - (useCellCenter ? Self.iconCenterOffset : 0)) / (itemHeight + rowSpacing)
        if let previous, range.contains(previous) {
            let old = previous - range.lowerBound
            if abs(x - CGFloat(old % columnCount)) < 0.57, abs(y - CGFloat(old / columnCount)) < 0.57 {
                return previous
            }
        }
        let column = min(columnCount - 1, max(0, Int(x.rounded())))
        let row = max(0, Int(y.rounded()))
        return min(range.upperBound - 1, range.lowerBound + row * columnCount + column)
    }

    var centeredGridHeight: CGFloat {
        max(0, panelHeight - verticalPadding * 2)
    }

    private var maximumHeight: CGFloat {
        max(0, min(720, size.height * 0.86 - titleArea))
    }

    var iconSize: CGFloat {
        // Match the home grid where possible. Dense folders reserve space for
        // labels and scroll once the icons reach the minimum usable size.
        let minimum = 48 * iconPreference.scale
        let gaps = CGFloat(rowCount - 1) * rowSpacing
        let available = (maximumHeight - 2 * verticalPadding - gaps) / CGFloat(rowCount)
        let fitting = max(minimum, available - labelArea)
        let widthLimit = min(itemWidth - 8, (itemWidth - 20) * iconPreference.scale)
        let heightLimit = iconPreference == .small ? fitting * iconPreference.scale : fitting
        let target = max(minimum, min(homeIconSize, heightLimit))
        return max(1, min(widthLimit, target).rounded(.down))
    }

    static let labelHeight: CGFloat = 17
    static let iconCenterOffset: CGFloat = (labelHeight + 5) / 2

    var labelSize: CGFloat { 13 }
    var itemWidth: CGFloat {
        let gaps = CGFloat(columnCount - 1) * columnSpacing
        return max(1, min(136, (panelWidth - horizontalPadding * 2 - gaps) / CGFloat(columnCount)).rounded(.down))
    }
    private var labelArea: CGFloat { iconPreference == .large ? 24 : 30 }
    var itemHeight: CGFloat { iconSize + labelArea }
    var columnSpacing: CGFloat { min(34, panelWidth * 0.025) }
    var rowSpacing: CGFloat { min(22, size.height * 0.025) * (iconPreference == .large ? 0.6 : 1) }

    var rowCount: Int {
        max(1, Int(ceil(Double(itemCount) / Double(columnCount))))
    }

    var columns: [SwiftUI.GridItem] {
        Array(
            repeating: SwiftUI.GridItem(.fixed(itemWidth), spacing: columnSpacing, alignment: .center),
            count: columnCount
        )
    }

    var panelRect: CGRect {
        let top = (size.height - panelHeight + titleArea) / 2
        return CGRect(
            x: (size.width - panelWidth) / 2,
            y: top,
            width: panelWidth,
            height: panelHeight
        )
    }
}
