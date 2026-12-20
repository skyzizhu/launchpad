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

@MainActor
final class HotCornerMonitor {
    var onTrigger: (() -> Void)?
    private var corner = LauncherCorner.disabled
    private var local: Any?
    private var global: Any?
    private var dwell: Task<Void, Never>?
    private var latchedFrame: CGRect?
    private var frames: [CGRect] = []

    func updateScreens() {
        dwell?.cancel()
        dwell = nil
        latchedFrame = nil
        frames = NSScreen.screens.map(\.frame)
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
        let point = NSEvent.mouseLocation
        if let frame = latchedFrame {
            if corner.contains(point, in: frame, distance: 18) { return }
            latchedFrame = nil
        }
        guard NSEvent.pressedMouseButtons == 0,
              let frame = frames.first(where: { corner.contains(point, in: $0, distance: 3) }) else {
            dwell?.cancel()
            dwell = nil
            return
        }
        guard dwell == nil else { return }
        dwell = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            guard let self else { return }
            dwell = nil
            guard NSEvent.pressedMouseButtons == 0,
                  corner.contains(NSEvent.mouseLocation, in: frame, distance: 3) else { return }
            latchedFrame = frame
            onTrigger?()
        }
    }
}
