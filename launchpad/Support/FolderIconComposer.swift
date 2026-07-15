//
//  FolderIconComposer.swift
//  OrbitPad
//
//  Composes a folder preview icon from up to 9 child app icons, mirroring the
//  classic Launchpad folder look: rounded translucent tile + 3x3 micro grid.
//

import AppKit
import Foundation

enum FolderIconComposer {
    static func compose(from icons: [NSImage]) -> NSImage {
        let edge: CGFloat = 128
        let size = CGSize(width: edge, height: edge)
        let result = NSImage(size: size)
        result.lockFocus()

        // Rounded translucent base.
        let baseRect = NSRect(origin: .zero, size: size).insetBy(dx: 6, dy: 6)
        let basePath = NSBezierPath(roundedRect: baseRect, xRadius: 26, yRadius: 26)
        NSColor.controlBackgroundColor.withAlphaComponent(0.55).setFill()
        basePath.fill()
        NSColor.white.withAlphaComponent(0.15).setStroke()
        basePath.lineWidth = 1.5
        basePath.stroke()

        let children = icons.prefix(9)
        guard !children.isEmpty else {
            result.unlockFocus()
            return result
        }

        let columns = children.count <= 1 ? 1 : (children.count <= 4 ? 2 : 3)
        let padding: CGFloat = 16
        let gap: CGFloat = 6
        let available = baseRect.width - padding * 2 - gap * CGFloat(columns - 1)
        let cell = available / CGFloat(columns)
        let cellSize = CGSize(width: cell, height: cell)

        for (index, icon) in children.enumerated() {
            let col = index % columns
            let row = index / columns
            let rows = Int(ceil(Double(children.count) / Double(columns)))
            let x = baseRect.minX + padding + CGFloat(col) * (cell + gap)
            // Top-aligned grid; vertically center if only one row.
            let totalHeight = CGFloat(rows) * cell + CGFloat(rows - 1) * gap
            let startY = baseRect.midY + totalHeight / 2 - cell
            let y = startY - CGFloat(row) * (cell + gap)
            drawRounded(icon, in: NSRect(x: x, y: y, width: cellSize.width, height: cellSize.height))
        }

        result.unlockFocus()
        result.size = CGSize(width: 64, height: 64)
        return result
    }

    private static func drawRounded(_ image: NSImage, in rect: NSRect) {
        let path = NSBezierPath(roundedRect: rect,
                                xRadius: rect.width * 0.22,
                                yRadius: rect.height * 0.22)
        NSGraphicsContext.current?.saveGraphicsState()
        path.addClip()
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0)
        NSGraphicsContext.current?.restoreGraphicsState()
    }
}
