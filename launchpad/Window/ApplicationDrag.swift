import SwiftUI

@MainActor
enum ApplicationDrag {
    // Begin the handoff while the dragged icon is still fully inside the
    // launcher. Keep the other edges available for paging and scrolling.
    static func internalDragBounds(size: CGSize, screen: CGRect, visible: CGRect) -> CGRect {
        var bounds = CGRect(origin: .zero, size: size)
        let margin = LauncherLayout.verticalPadding(for: size.height) + LauncherLayout.pageControlHeight
        if visible.minX > screen.minX {
            bounds.origin.x += margin
            bounds.size.width -= margin
        } else if visible.maxX < screen.maxX {
            bounds.size.width -= margin
        } else {
            bounds.origin.y += margin
            bounds.size.height -= margin
        }
        return bounds
    }

    static func operations(for context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.link, .copy, .generic] : .generic
    }

    static func fileURL(for app: AppItem) -> URL? {
        let url = app.bundleURL
        guard !app.isHidden, url.isFileURL, url.pathExtension.lowercased() == "app",
              !app.isMissing else { return nil }
        // Preserve the public bundle URL, including the Safari entry point.
        return url
    }

    static func item(for app: AppItem, center: CGPoint, size: CGFloat) -> NSDraggingItem? {
        guard let url = fileURL(for: app) else { return nil }
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        let image = IconCache.shared.appIcon(for: app)
        let frame = CGRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size)
        item.setDraggingFrame(frame, contents: image)
        return item
    }
}

/// Keep the same provisional layout if the pointer returns from the Dock.
/// Register only for the duration of our own drag and never import files.
final class LauncherDragStage: NSView {
    enum Event {
        case move(CGPoint), leave, drop(CGPoint), systemImageReady, end
    }

    private(set) var onDragEvent: ((Event) -> Void)?

    private var waitingForImage = false

    // beginDraggingSession returns before AppKit draws the drag image. Keep
    // the in-grid preview alive until the first native movement callback.
    func systemImageMoved() {
        guard waitingForImage else { return }
        waitingForImage = false
        onDragEvent?(.systemImageReady)
    }

    func beginExport(_ update: @escaping (Event) -> Void) {
        endExport()
        waitingForImage = true
        onDragEvent = update
        registerForDraggedTypes([.fileURL])
    }

    func endExport() {
        guard let update = onDragEvent else { return }
        waitingForImage = false
        onDragEvent = nil
        unregisterDraggedTypes()
        update(.end)
    }

    func location(from source: Any?, at location: CGPoint) -> CGPoint? {
        guard onDragEvent != nil, let panel = window as? OrbitPadPanel,
              source as? OrbitPadPanel === panel,
              panel.containsContentPoint(location) else { return nil }
        let point = convert(location, from: nil)
        return CGPoint(x: point.x, y: bounds.height - point.y)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        draggingUpdated(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let point = location(from: sender.draggingSource, at: sender.draggingLocation) else {
            onDragEvent?(.leave)
            return []
        }
        onDragEvent?(.move(point))
        return .generic
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        onDragEvent?(.leave)
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        location(from: sender.draggingSource, at: sender.draggingLocation) != nil
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let point = location(from: sender.draggingSource, at: sender.draggingLocation) else { return false }
        onDragEvent?(.drop(point))
        endExport()
        return true
    }
}

extension OrbitPadPanel: NSDraggingSource {
    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        ApplicationDrag.operations(for: context)
    }

    func draggingSession(_ session: NSDraggingSession, movedTo point: NSPoint) {
        stage.systemImageMoved()
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint,
                         operation: NSDragOperation) {
        guard exportingApplication else { return }
        stage.endExport()
        if !operation.isEmpty, isVisible, !isClosing {
            NotificationCenter.default.post(name: .orbitPadDismissPanel, object: nil)
        }
    }
}

extension View {
    /// Search and header shortcuts have no internal ordering gesture.
    @ViewBuilder
    func applicationFileDrag(_ app: AppItem?) -> some View {
        if let app {
            onDrag {
                guard let url = ApplicationDrag.fileURL(for: app) else { return NSItemProvider() }
                return NSItemProvider(object: url as NSURL)
            }
        } else {
            self
        }
    }
}
