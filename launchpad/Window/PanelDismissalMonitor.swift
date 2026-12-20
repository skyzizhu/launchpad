import AppKit

/// Capture the intent before tracking the status button. AppKit may hand
/// focus back to the previous application between the press and release.
enum StatusItemIntent {
    case open, close, ignore

    static func resolve(visible: Bool, closing: Bool, pending: Bool,
                        alreadyHandled: Bool) -> Self {
        if alreadyHandled { return .ignore }
        if pending || (visible && !closing) { return .close }
        return .open
    }
}

/// One physical press supplies at most one action. An open request counts as
/// visible even while AppKit is still unwinding its menu bar tracking loop.
struct StatusItemInteraction {
    private var press: (time: TimeInterval, intent: StatusItemIntent)?
    private var lastRelease: TimeInterval = -.infinity
    private var queuedOpen: TimeInterval?

    var hasQueuedOpen: Bool { queuedOpen != nil }

    mutating func begin(at time: TimeInterval, visible: Bool, closing: Bool, pending: Bool,
                        lastDismissal: TimeInterval) {
        guard time > lastRelease, time != press?.time else { return }
        press = (time, .resolve(visible: visible, closing: closing, pending: pending || hasQueuedOpen,
                                alreadyHandled: time <= lastDismissal))
    }

    mutating func release(at time: TimeInterval) -> StatusItemIntent {
        guard let press, time >= press.time else { return .ignore }
        self.press = nil
        lastRelease = time
        if press.intent == .open { queuedOpen = time }
        if press.intent == .close { queuedOpen = nil }
        return press.intent
    }

    mutating func consumeOpen(at time: TimeInterval) -> Bool {
        guard queuedOpen == time else { return false }
        queuedOpen = nil
        return true
    }

    mutating func cancelPress() { press = nil }
    mutating func cancelOpen() { queuedOpen = nil }
}

/// Dock sends the reopen after mouse-up, sometimes after the entire fade.
/// The session's left-down counter survives pointer motion, Dock magnification
/// and a long press. A second physical click always has a new counter.
struct DockPressTracker {
    private var outsideDown: UInt32?

    mutating func record(down: UInt32) {
        outsideDown = down
    }

    mutating func consume(down: UInt32, secondsSinceRelease: TimeInterval) -> Bool {
        defer { outsideDown = nil }
        // Expire unrelated requests (e.g. opening from Finder) after release.
        return outsideDown == down && secondsSinceRelease <= 0.5
    }
}

enum DockReopenIntent {
    case show, hide, alreadyDismissing

    static func resolve(visible: Bool, closing: Bool, pending: Bool, outsidePress: Bool) -> Self {
        if closing || outsidePress { return .alreadyDismissing }
        return visible || pending ? .hide : .show
    }
}

/// The reopen event, application activation and window fade can finish in
/// any order. A later switch to another application always wins.
enum DockActivationAction {
    case waitForDismissal, waitForActivation, restore, cancel

    static func resolve(panelOnScreen: Bool, settingsKey: Bool, ownerAvailable: Bool,
                        launcherActive: Bool, switchedElsewhere: Bool) -> Self {
        if settingsKey || !ownerAvailable || switchedElsewhere { return .cancel }
        if panelOnScreen { return .waitForDismissal }
        return launcherActive ? .restore : .waitForActivation
    }
}

/// Only installed while the launcher is up. A click in a nonactivating
/// window (or scrolling another app) need not make LaunchSpace resign active.
@MainActor
final class PanelDismissalMonitor {
    private var local: Any?
    private var global: Any?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var generation = 0
    private var dockPress = DockPressTracker()

    private static let events: NSEvent.EventTypeMask = [
        .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel,
        .swipe, .magnify, .smartMagnify, .rotate
    ]

    static func isIntentional(_ event: NSEvent, since start: TimeInterval) -> Bool {
        guard event.timestamp >= start else { return false }
        switch event.type {
        case .scrollWheel:
            guard event.momentumPhase.isEmpty,
                  event.phase.intersection([.mayBegin, .cancelled, .ended]).isEmpty else { return false }
            return event.scrollingDeltaX != 0 || event.scrollingDeltaY != 0
        case .magnify, .rotate, .swipe:
            return event.phase.intersection([.mayBegin, .cancelled, .ended]).isEmpty
        case .leftMouseDown, .rightMouseDown, .otherMouseDown, .smartMagnify:
            return true
        default:
            return false
        }
    }

    static func hitsStatusItem(_ event: NSEvent, window: NSWindow?) -> Bool {
        guard event.type == .leftMouseDown, let window else { return false }
        // AppKit forwards presses in the status item's padding to its button,
        // even when the original down is outside the button's visual bounds.
        if let target = event.window { return target === window }
        // Global events have no local target and carry screen coordinates.
        // The pointer can stop exactly on the screen's top edge. CGRect's
        // half-open maxY would count that forwarded press as an outside click.
        let point = event.locationInWindow
        let frame = window.frame
        return point.x >= frame.minX && point.x < frame.maxX &&
               point.y > frame.minY && point.y <= frame.maxY
    }

    static func belongsToPanel(_ event: NSEvent, panel: OrbitPadPanel) -> Bool {
        if let target = event.window {
            if target === panel {
                return panel.containsContentPoint(event.locationInWindow)
            }
            return target.sheetParent === panel || target.parent === panel
        }
        return panel.containsContentPoint(panel.convertPoint(fromScreen: event.locationInWindow))
    }

    func start(panel: OrbitPadPanel, statusButton: NSStatusBarButton?,
               restoreFocus: @escaping @MainActor () -> Void, dismiss: @escaping @MainActor () -> Void) {
        stop()
        dockPress = DockPressTracker()
        let token = generation
        let start = ProcessInfo.processInfo.systemUptime
        let close: @MainActor () -> Void = { [weak self, weak panel] in
            guard self?.generation == token, let panel, panel.isVisible, !panel.isClosing,
                  panel.attachedSheet == nil else { return }
            dismiss()
        }

        // The same pinch can produce magnify/scroll events in the previous
        // application while the preview intentionally leaves it key.
        func accepts(_ event: NSEvent) -> Bool {
            guard Self.isIntentional(event, since: start) else { return false }
            return !panel.isTrackingPinch || [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(event.type)
        }

        local = NSEvent.addLocalMonitorForEvents(matching: Self.events) { [weak panel, weak statusButton] event in
            guard let panel, accepts(event) else { return event }
            if Self.hitsStatusItem(event, window: statusButton?.window) { return event }
            if !Self.belongsToPanel(event, panel: panel) { close() }
            return event
        }
        global = NSEvent.addGlobalMonitorForEvents(matching: Self.events) { [weak self, weak statusButton] event in
            guard let self, generation == token, accepts(event),
                  !Self.hitsStatusItem(event, window: statusButton?.window) else { return }
            if event.type == .leftMouseDown {
                dockPress.record(down: CGEventSource.counterForEventType(.combinedSessionState, eventType: .leftMouseDown))
            }
            close()
        }

        observe(NSWindow.didResignKeyNotification, object: panel) { [weak self, weak panel] in
            // Allow AppKit to attach a sheet or finish a transient focus change.
            Task { @MainActor in
                guard self?.generation == token, let panel, !panel.isKeyWindow,
                      panel.attachedSheet == nil else { return }
                // A nonactivating panel can lose key status without any outside
                // input. Only a real replacement window confirms a focus switch.
                if let next = NSApp.keyWindow, next !== panel {
                    if next.parent !== panel && next.sheetParent !== panel { close() }
                } else if !panel.isPresenting, NSApp.modalWindow == nil,
                          panel.containsContentPoint(panel.mouseLocationOutsideOfEventStream) {
                    restoreFocus()
                }
            }
        }
        observe(NSWorkspace.activeSpaceDidChangeNotification,
                center: NSWorkspace.shared.notificationCenter, action: close)
        observe(NSWorkspace.screensDidSleepNotification,
                center: NSWorkspace.shared.notificationCenter, action: close)
        // Track the menu bar only. Context menus on app icons belong to the launcher.
        if let menu = NSApp.mainMenu {
            observe(NSMenu.didBeginTrackingNotification, object: menu, action: close)
            for item in menu.items {
                if let submenu = item.submenu {
                    observe(NSMenu.didBeginTrackingNotification, object: submenu, action: close)
                }
            }
        }
    }

    // Clicking our Dock tile can deliver both an external down event and
    // a reopen request. Only consume the request from the very same click.
    func consumeDockPress() -> Bool {
        dockPress.consume(
            down: CGEventSource.counterForEventType(.combinedSessionState, eventType: .leftMouseDown),
            secondsSinceRelease: CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseUp)
        )
    }

    private func observe(_ name: Notification.Name, object: AnyObject? = nil,
                         center: NotificationCenter = .default, action: @escaping @MainActor () -> Void) {
        let token = center.addObserver(forName: name, object: object, queue: .main) { _ in
            MainActor.assumeIsolated { action() }
        }
        observers.append((center, token))
    }

    func stop() {
        generation += 1
        if let local { NSEvent.removeMonitor(local) }
        if let global { NSEvent.removeMonitor(global) }
        local = nil
        global = nil
        for (center, token) in observers { center.removeObserver(token) }
        observers.removeAll()
    }
}
