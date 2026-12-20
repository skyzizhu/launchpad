import AppKit

enum LauncherCorner: String, CaseIterable {
    case disabled, topLeft, topRight, bottomLeft, bottomRight

    var title: AppSettings.TextKey {
        switch self {
        case .disabled: .trackpadOff
        case .topLeft: .topLeft
        case .topRight: .topRight
        case .bottomLeft: .bottomLeft
        case .bottomRight: .bottomRight
        }
    }

    func contains(_ point: CGPoint, in frame: CGRect, distance: CGFloat) -> Bool {
        guard self != .disabled, point.x >= frame.minX, point.x <= frame.maxX,
              point.y >= frame.minY, point.y <= frame.maxY else { return false }
        let left = self == .topLeft || self == .bottomLeft
        let top = self == .topLeft || self == .topRight
        let dx = left ? point.x - frame.minX : frame.maxX - point.x
        let dy = top ? frame.maxY - point.y : point.y - frame.minY
        return dx <= distance && dy <= distance
    }
}

/// A corner is armed by leaving its release area, never by a screen refresh
/// or a change in launcher visibility while the pointer is still there.
struct HotCornerVisit {
    private var heldFrame: CGRect?

    mutating func synchronize(_ corner: LauncherCorner, at point: CGPoint, screens: [CGRect]) {
        let previous = heldFrame
        heldFrame = screens.first { corner.contains(point, in: $0, distance: $0 == previous ? 18 : 3) }
    }

    mutating func candidate(_ corner: LauncherCorner, at point: CGPoint, screens: [CGRect]) -> CGRect? {
        if let heldFrame, corner.contains(point, in: heldFrame, distance: 18) { return nil }
        heldFrame = nil
        return screens.first { corner.contains(point, in: $0, distance: 3) }
    }
}

@MainActor
final class HotCornerMonitor {
    var onTrigger: (() -> Void)?
    private var corner = LauncherCorner.disabled
    private var local: Any?
    private var global: Any?
    private var dwell: Task<Void, Never>?
    private var visit = HotCornerVisit()
    private var frames: [CGRect] = []

    func updateScreens() {
        frames = NSScreen.screens.map(\.frame)
        synchronize()
    }

    func synchronize() {
        dwell?.cancel()
        dwell = nil
        visit.synchronize(corner, at: NSEvent.mouseLocation, screens: frames)
    }

    func configure(_ next: LauncherCorner) {
        guard corner != next else { return }
        if let local { NSEvent.removeMonitor(local) }
        if let global { NSEvent.removeMonitor(global) }
        local = nil
        global = nil
        corner = next
        updateScreens()
        guard next != .disabled else { return }
        local = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
            self?.moved()
            return event
        }
        global = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            self?.moved()
        }
    }

    private func moved() {
        guard NSEvent.pressedMouseButtons == 0,
              let frame = visit.candidate(corner, at: NSEvent.mouseLocation, screens: frames) else {
            dwell?.cancel()
            dwell = nil
            return
        }
        guard dwell == nil else { return }
        dwell = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            guard let self else { return }
            dwell = nil
            let point = NSEvent.mouseLocation
            guard NSEvent.pressedMouseButtons == 0,
                  corner.contains(point, in: frame, distance: 3) else { return }
            visit.synchronize(corner, at: point, screens: frames)
            onTrigger?()
        }
    }
}
