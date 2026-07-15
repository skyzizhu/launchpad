//
//  GridGeometry.swift
//  OrbitPad
//
//  Computes the page capacity and item sizing for a given screen, so the grid
//  tiles the whole available area while keeping the classic "big icon, big
//  spacing" feel.
//

import AppKit
import Foundation

/// Pure value describing how one page of the grid is laid out.
struct GridGeometry: Equatable {
    let columns: Int
    let rows: Int
    let iconSize: CGFloat
    let cellWidth: CGFloat
    let labelWidth: CGFloat
    let interitemSpacing: CGFloat
    let lineSpacing: CGFloat
    let horizontalInset: CGFloat
    let topInset: CGFloat
    let bottomInset: CGFloat

    /// Maximum slots per page.
    var capacity: Int { columns * rows }

    /// Height of a full page's grid area. Short pages use this fixed height so
    /// their first row starts at the same vertical position as full pages.
    var fullPageGridHeight: CGFloat {
        let itemHeight = iconSize + 6 + 18 + 12
        return topInset
            + bottomInset
            + CGFloat(rows) * itemHeight
            + CGFloat(max(0, rows - 1)) * lineSpacing
    }

    /// Compute a geometry that fills `availableSize` (the page content area)
    /// with classic Launchpad proportions.
    static func resolve(for availableSize: CGSize) -> GridGeometry {
        let columns = 7
        let rows = 5

        let sideInsetTarget = min(max(availableSize.width * 0.105, 56), 180)
        let usableWidth = max(320, availableSize.width - sideInsetTarget * 2)
        let targetColumnSpacing = min(max(availableSize.width * 0.028, 34), 72)
        let maximumCellWidth = max(
            64,
            (usableWidth - CGFloat(columns - 1) * targetColumnSpacing) / CGFloat(columns)
        )

        let topInset: CGFloat = availableSize.height >= 820 ? 18 : 12
        let bottomInset: CGFloat = availableSize.height >= 820 ? 24 : 16
        let targetLineSpacing = min(max(availableSize.height * 0.04, 26), 40)
        let maximumIconHeight = (
            availableSize.height
                - topInset
                - bottomInset
                - CGFloat(rows - 1) * targetLineSpacing
        ) / CGFloat(rows) - 38

        let preferredIconSize = availableSize.width >= 2_450 || availableSize.height >= 1_350 ? 100 : 92
        let iconSize = min(max(54, min(maximumCellWidth - 42, maximumIconHeight)), CGFloat(preferredIconSize))
        let cellWidth = min(maximumCellWidth, iconSize + 62)
        let labelWidth = min(cellWidth - 8, iconSize + 46)

        let spacingSlots = max(columns - 1, 1)
        let interitemSpacing = max(
            28,
            min(76, (usableWidth - CGFloat(columns) * cellWidth) / CGFloat(spacingSlots))
        )
        let finalUsedWidth = CGFloat(columns) * cellWidth + CGFloat(columns - 1) * interitemSpacing
        let horizontalInset = max(36, (availableSize.width - finalUsedWidth) / 2)

        return GridGeometry(
            columns: columns,
            rows: rows,
            iconSize: iconSize,
            cellWidth: cellWidth,
            labelWidth: labelWidth,
            interitemSpacing: interitemSpacing,
            lineSpacing: targetLineSpacing,
            horizontalInset: horizontalInset,
            topInset: topInset,
            bottomInset: bottomInset
        )
    }

    /// Resolve geometry for a specific NSScreen, accounting for search bar and
    /// page dots chrome.
    static func resolve(forScreen screen: NSScreen) -> GridGeometry {
        let visible = screen.visibleFrame.size
        // Reserve room for the search bar on top and page dots at the bottom.
        let content = CGSize(width: visible.width, height: visible.height - 168)
        return resolve(for: content)
    }
}
