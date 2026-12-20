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
    private var outsidePress: (time: TimeInterval, point: CGPoint)?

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
        default:
            return true
        }
    }

    // Menu bar events can be forwarded by another process. A focus or
    // outside-click dismissal may have already handled this exact press.
    static func shouldToggle(for event: NSEvent, lastDismissal: TimeInterval) -> Bool {
        event.type != .leftMouseDown || event.timestamp > lastDismissal
    }

    static func hitsStatusButton(_ event: NSEvent, button: NSButton?) -> Bool {
        guard event.type == .leftMouseDown, let button, let window = button.window else { return false }
        let point = event.window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
        return window.convertToScreen(button.convert(button.bounds, to: nil)).contains(point)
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

    func start(panel: OrbitPadPanel, statusButton: NSStatusBarButton?, dismiss: @escaping @MainActor () -> Void) {
        stop()
        outsidePress = nil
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
            if Self.hitsStatusButton(event, button: statusButton) { return event }
            if !Self.belongsToPanel(event, panel: panel) { close() }
            return event
        }
        global = NSEvent.addGlobalMonitorForEvents(matching: Self.events) { [weak self, weak statusButton] event in
            guard let self, generation == token, accepts(event),
                  !Self.hitsStatusButton(event, button: statusButton) else { return }
            if event.type == .leftMouseDown {
                outsidePress = (event.timestamp, event.locationInWindow)
            }
            close()
        }

        observe(NSWindow.didResignKeyNotification, object: panel) { [weak panel] in
            // Allow AppKit to attach a sheet or finish a transient focus change.
            Task { @MainActor in
                guard let panel, !panel.isKeyWindow, panel.attachedSheet == nil,
                      NSApp.keyWindow?.parent !== panel else { return }
                // Menu tracking can briefly leave the app without a key
                // window. The presentation completion rechecks keyboard focus.
                // Outside input, Space and application switches still dismiss.
                if panel.isPresenting && NSApp.keyWindow == nil { return }
                close()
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
        defer { outsidePress = nil }
        guard let press = outsidePress,
              ProcessInfo.processInfo.systemUptime - press.time <= NSEvent.doubleClickInterval else { return false }
        let point = NSEvent.mouseLocation
        return hypot(press.point.x - point.x, press.point.y - point.y) <= 8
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
