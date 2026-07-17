//
//  AppDelegate.swift
//  OrbitPad
//
//  App lifecycle, status item, hotkey wiring, panel presentation, and global
//  keyboard event forwarding.
//

import AppKit
import Combine
import SwiftUI

// NOTE: This type is instantiated manually in main.swift (we removed the
// storyboard, so `@main`/NSApplicationMain would not wire up the delegate on
// its own). Do NOT add `@main` here — main.swift owns the entry point.

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    // MARK: - Owned objects

    private lazy var viewModel = OrbitPadViewModel()
    private lazy var settings = AppSettings()
    private lazy var panel = OrbitPadPanel()
    private let appDirectoryMonitor = ApplicationDirectoryMonitor()
    private var hostView: NSView?
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var localKeyMonitor: Any?
    private var flagsMonitor: Any?
    private var menuBarCoverWindow: NSWindow?
    private var menuBarOverlayAlpha = LaunchpadBackdrop.baseVeilAlpha
    private var statusMenuWindow: NSWindow?
    private var statusMenuMonitor: Any?
    private var bootstrapTask: Task<Void, Never>?
    private var isBootstrapped = false
    private var pendingPresentAfterBootstrap = false
    private var hasPresentedPanel = false
    private var settingsCancellable: AnyCancellable?
    private var settingsRefreshScheduled = false
    private let menuBarCoverOverlap: CGFloat = 8

    /// Diagnostic logger: writes to ~/Library/Logs/OrbitPad.log AND stderr, so
    /// output is visible whether launched via Xcode, `open`, or the binary.
    private func log(_ message: String) {
        let line = "[\(Date())] \(message)\n"
        if let data = line.data(using: .utf8) {
            FileHandle.standardError.write(data)
        }
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("OrbitPad.log", isDirectory: false)
        if FileManager.default.fileExists(atPath: url.path) {
            if let handle = try? FileHandle(forWritingTo: url) {
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: line.data(using: .utf8) ?? Data())
                try? handle.close()
            }
        } else {
            try? (line.data(using: .utf8) ?? Data()).write(to: url)
        }
    }

    // MARK: - Launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        log("🟢 applicationDidFinishLaunching")
        UserDefaults.standard.removeObject(forKey: "OrbitPad.demoDockEnabled")
        installStatusItem()
        installSettingsObservation()
        installKeyForwarding()
        installNotifications()
        installApplicationDirectoryMonitor()

        HotkeyService.shared.onToggle = { [weak self] in self?.togglePanel() }
        HotkeyService.shared.start(initial: settings.hotkeyPreset.hotkey)
        TrackpadGestureService.shared.onAction = { [weak self] action in
            guard let self else { return }
            switch action {
            case .toggle:
                togglePanel()
            case .show:
                presentPanel()
            case .hide:
                dismissPanel()
            }
        }
        TrackpadGestureService.shared.onStatusChange = { [weak self] status in
            self?.settings.updateTrackpadServiceStatus(status)
        }
        TrackpadGestureService.shared.start(preset: settings.trackpadGesture)
        settings.updateTrackpadServiceStatus(TrackpadGestureService.shared.currentStatus())
        prepareHostView(for: NSScreen.main ?? panel.screen)

        // Background scan starts immediately. The first presentation waits for
        // this to finish so the opening animation does not fight page creation.
        bootstrapTask = Task { [weak self] in
            guard let self else { return }
            await viewModel.bootstrap()
            await MainActor.run {
                self.isBootstrapped = true
                self.bootstrapTask = nil
                if self.pendingPresentAfterBootstrap {
                    self.pendingPresentAfterBootstrap = false
                    self.presentPanel()
                }
            }
        }

        // Show the panel right after launch so first-time users see it works.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.presentPanel()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        bootstrapTask?.cancel()
        hideMenuBarCover()
        HotkeyService.shared.stop()
        TrackpadGestureService.shared.stop()
        if let monitor = localKeyMonitor { NSEvent.removeMonitor(monitor) }
        if let monitor = flagsMonitor { NSEvent.removeMonitor(monitor) }
        if let monitor = statusMenuMonitor { NSEvent.removeMonitor(monitor) }
        settingsCancellable?.cancel()
        appDirectoryMonitor.stop()
    }

    func applicationDidResignActive(_ notification: Notification) {
        if panel.isVisible {
            dismissPanel()
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard settingsWindow?.isVisible == true else { return }
        settings.refreshGlobalShortcutPermissions(rebuildEventTap: true)
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    // Dock click reopens the panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        presentPanel()
        return true
    }

    // MARK: - Status item

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let button = item.button
        button?.image = NSImage(
            systemSymbolName: "circle.grid.3x3.fill",
            accessibilityDescription: "OrbitPad"
        )
        button?.image?.isTemplate = true
        button?.target = self
        button?.action = #selector(handleStatusItemClick(_:))
        button?.sendAction(on: [.leftMouseUp, .rightMouseUp])

        statusItem = item
    }

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            presentPanel()
            return
        }

        if event.type == .rightMouseUp {
            showStatusMenu(from: sender)
        } else {
            hideStatusMenu()
            presentPanel()
        }
    }

    private func showStatusMenu(from button: NSStatusBarButton) {
        if statusMenuWindow?.isVisible == true {
            hideStatusMenu()
            return
        }

        let size = NSSize(width: 184, height: 118)
        guard let buttonWindow = button.window else { return }
        let buttonFrame = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = buttonWindow.screen ?? NSScreen.main
        let screenFrame = screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        var origin = NSPoint(
            x: buttonFrame.midX - size.width / 2,
            y: buttonFrame.minY - size.height - 1
        )
        origin.x = min(max(origin.x, screenFrame.minX + 8), screenFrame.maxX - size.width - 8)
        origin.y = max(origin.y, screenFrame.minY + 8)

        let window = NSPanel(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.appearance = settings.theme.appearance
        window.level = .popUpMenu
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(
            rootView: StatusMenuView(
                settings: settings,
                onOpen: { [weak self] in
                    self?.hideStatusMenu()
                    self?.presentPanel()
                },
                onSettings: { [weak self] in
                    self?.hideStatusMenu()
                    self?.showSettingsWindow()
                },
                onQuit: { [weak self] in
                    self?.hideStatusMenu()
                    NSApp.terminate(nil)
                }
            )
        )

        statusMenuWindow = window
        window.orderFrontRegardless()
        installStatusMenuDismissMonitor()
    }

    private func hideStatusMenu() {
        statusMenuWindow?.orderOut(nil)
        statusMenuWindow = nil
        if let monitor = statusMenuMonitor {
            NSEvent.removeMonitor(monitor)
            statusMenuMonitor = nil
        }
    }

    private func installStatusMenuDismissMonitor() {
        if let monitor = statusMenuMonitor {
            NSEvent.removeMonitor(monitor)
        }
        statusMenuMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.hideStatusMenu()
            }
        }
    }

    @objc private func showSettingsWindow() {
        settings.refreshLaunchAtLoginStatus()
        settings.refreshGlobalShortcutPermissions(rebuildEventTap: true)
        if let settingsWindow {
            refreshLocalizedChrome()
            settingsWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 570),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = settings.text(.settingsTitle)
        window.appearance = settings.theme.appearance
        window.isReleasedWhenClosed = false
        window.center()
        window.contentView = NSHostingView(
            rootView: SettingsView(settings: settings)
                .environmentObject(settings)
                .environment(\.layoutDirection, settings.layoutDirection)
                .environment(\.locale, settings.locale)
                .preferredColorScheme(settings.colorScheme)
        )

        settingsWindow = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Panel

    @objc func togglePanel() {
        if panel.isVisible {
            dismissPanel()
        } else {
            presentPanel()
        }
    }

    @objc func presentPanel() {
        // A click on our own status item is not observed by the global dismiss
        // monitor, so always retire the context menu before revealing the panel.
        hideStatusMenu()
        guard isBootstrapped else {
            pendingPresentAfterBootstrap = true
            return
        }
        guard !panel.isVisible || panel.isClosing else { return }
        log("🔵 presentPanel")
        let isFirstPresentation = !hasPresentedPanel
        hasPresentedPanel = true

        guard let screen = invocationScreen() ?? NSScreen.main ?? panel.screen else {
            log("🔴 no screen")
            return
        }

        viewModel.updateGeometry(for: screen)
        IconCache.shared.preloadAsync(
            items: viewModel.pageItems(around: viewModel.currentPage)
        )
        prepareHostView(for: screen)
        NotificationCenter.default.post(name: .orbitPadWillPresentPanel, object: nil)

        NSApp.activate(ignoringOtherApps: true)

        showMenuBarCover(on: screen)
        panel.present(
            on: screen,
            content: hostView!,
            alongsideAnimation: { [weak self] in
                self?.animateMenuBarCover(showing: true)
            },
            stabilizeBeforeAnimating: isFirstPresentation
        )

        log("🔵 panel presented, isVisible=\(panel.isVisible), frame=\(panel.frame)")
    }

    private func prepareHostView(for screen: NSScreen?) {
        let size = screen?.frame.size ?? NSScreen.main?.frame.size ?? NSSize(width: 1280, height: 800)
        if let hostView {
            hostView.frame = NSRect(origin: .zero, size: size)
            hostView.needsLayout = true
            hostView.layoutSubtreeIfNeeded()
            return
        }

        let host = NSHostingView(
            rootView: OrbitPadRootView(viewModel: viewModel)
                .environmentObject(settings)
                .environment(\.layoutDirection, settings.layoutDirection)
                .environment(\.locale, settings.locale)
                .preferredColorScheme(settings.colorScheme)
        )
        host.frame = NSRect(origin: .zero, size: size)
        host.autoresizingMask = [.width, .height]
        host.wantsLayer = true
        host.needsLayout = true
        host.layoutSubtreeIfNeeded()
        hostView = host
    }

    func dismissPanel() {
        guard panel.isVisible || panel.isOpenAnimating else { return }
        guard !panel.isClosing else { return }
        viewModel.closeFolder()
        NotificationCenter.default.post(name: .orbitPadWillDismissPanel, object: nil)
        panel.dismiss(
            alongsideAnimation: { [weak self] in
                self?.animateMenuBarCover(showing: false)
            },
            completion: { [weak self] in
                self?.hideMenuBarCover()
            }
        )
    }

    private func showMenuBarCover(on screen: NSScreen) {
        let screenFrame = screen.frame
        let visibleFrame = screen.visibleFrame
        let menuBarHeight = screenFrame.maxY - visibleFrame.maxY
        guard menuBarHeight > 0 else { return }

        // Extend the cover slightly into the main panel. Both windows render
        // the same full-screen wallpaper slice, so the overlap hides the
        // window boundary without introducing a visible transition layer.
        let coverHeight = ceil(menuBarHeight) + menuBarCoverOverlap
        let frame = NSRect(
            x: screenFrame.minX,
            y: screenFrame.maxY - coverHeight,
            width: screenFrame.width,
            height: coverHeight
        )

        let window: NSWindow
        if let existing = menuBarCoverWindow {
            window = existing
            window.setFrame(frame, display: true)
        } else {
            window = NSWindow(
                contentRect: frame,
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            window.isOpaque = true
            window.backgroundColor = .black
            window.hasShadow = false
            window.ignoresMouseEvents = false
            window.level = .statusBar
            window.collectionBehavior = [
                .canJoinAllSpaces,
                .fullScreenAuxiliary,
                .ignoresCycle
            ]
            menuBarCoverWindow = window
        }
        // A transparent backing is composited differently from the opaque
        // main panel on light and dark appearances, which makes the two
        // wallpaper slices look like separate layers.
        window.isOpaque = true
        window.backgroundColor = .black

        let backgroundView: BlurredBackgroundView
        if let existing = window.contentView as? BlurredBackgroundView {
            backgroundView = existing
        } else {
            backgroundView = BlurredBackgroundView(frame: NSRect(origin: .zero, size: frame.size))
            backgroundView.autoresizingMask = [.width, .height]
            window.contentView = backgroundView
        }
        backgroundView.onMouseDown = { [weak self] in
            self?.dismissPanel()
        }

        backgroundView.fillFullscreen(size: frame.size)
        backgroundView.needsLayout = true
        backgroundView.layoutSubtreeIfNeeded()
        backgroundView.captureFullscreenAlignedSlice(
            screen: screen,
            sliceFrameInScreen: frame
        )
        backgroundView.setBottomFadeHeight(0)
        backgroundView.setDockCutout(.zero)
        backgroundView.setVeilAlpha(LaunchpadBackdrop.baseVeilAlpha)
        menuBarOverlayAlpha = LaunchpadBackdrop.baseVeilAlpha
        backgroundView.fillFullscreen(size: frame.size)
        window.contentView?.layer?.removeAllAnimations()
        backgroundView.backdropAlpha = 1
        backgroundView.contentAlpha = 1
        window.alphaValue = 1
        window.orderFrontRegardless()
    }

    private func animateMenuBarCover(showing: Bool) {
        guard let window = menuBarCoverWindow else { return }
        guard let backgroundView = window.contentView as? BlurredBackgroundView else {
            window.animator().alphaValue = showing ? 1 : 0
            return
        }

        // Keep the opaque cover's wallpaper fully rendered while hiding. Fading
        // its child layers would expose the window's black backing for the last
        // frames of the transition. Animate the whole window instead so the
        // system menu bar is revealed in lockstep with the main panel.
        backgroundView.removeVisualAnimations()
        backgroundView.backdropAlpha = 1
        backgroundView.contentAlpha = 1

        if showing {
            window.alphaValue = 1
        } else {
            window.animator().alphaValue = 0
        }
    }

    private func hideMenuBarCover() {
        menuBarCoverWindow?.orderOut(nil)
        menuBarCoverWindow?.alphaValue = 0
    }

    // MARK: - Keyboard

    private func installKeyForwarding() {
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self else { return event }
            return self.handleKeyEvent(event) ? nil : event
        }

        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged]) { [weak self] event in
            self?.handleFlagsChanged(event)
            return event
        }

    }

    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command),
           event.charactersIgnoringModifiers?.lowercased() == "f" {
            NotificationCenter.default.post(name: .orbitPadFocusSearch, object: nil)
            return true
        }

        let textInputActive = isTextInputActive(in: event.window)
        if textInputActive, event.modifierFlags.contains(.command) {
            return false
        }

        switch event.keyCode {
        case 53:
            NotificationCenter.default.post(name: .orbitPadEscape, object: nil)
            return true

        case 36:
            guard !textInputActive else { return false }
            viewModel.launchSelected()
            if viewModel.selectedItem?.app != nil {
                dismissPanel()
            }
            return true

        case 123:
            guard !textInputActive else { return false }
            if viewModel.searchQuery.isEmpty {
                NotificationCenter.default.post(name: .orbitPadPageLeft, object: nil)
            } else {
                viewModel.moveSelection(direction: .left)
            }
            return true

        case 124:
            guard !textInputActive else { return false }
            if viewModel.searchQuery.isEmpty {
                NotificationCenter.default.post(name: .orbitPadPageRight, object: nil)
            } else {
                viewModel.moveSelection(direction: .right)
            }
            return true

        case 125:
            guard !textInputActive else { return false }
            viewModel.moveSelection(direction: .down)
            return true

        case 126:
            guard !textInputActive else { return false }
            viewModel.moveSelection(direction: .up)
            return true

        default:
            return false
        }
    }

    private func isTextInputActive(in window: NSWindow?) -> Bool {
        guard let responder = window?.firstResponder else { return false }
        if responder is NSTextView || responder is NSTextField { return true }
        return String(describing: type(of: responder)).contains("FieldEditor")
    }

    private func handleFlagsChanged(_ event: NSEvent) {
        viewModel.isEditing = event.modifierFlags.contains(.option)
    }

    private func installNotifications() {
        NotificationCenter.default.addObserver(
            forName: .orbitPadDismissPanel,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.dismissPanel()
            }
        }

        NotificationCenter.default.addObserver(
            forName: .orbitPadOpenPanel,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.presentPanel()
            }
        }

        NotificationCenter.default.addObserver(
            forName: .orbitPadMenuBarOverlayDimChanged,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let alpha = notification.userInfo?["alpha"] as? CGFloat else { return }
            let duration = notification.userInfo?["duration"] as? TimeInterval ?? 0.16
            Task { @MainActor [weak self] in
                self?.setMenuBarOverlayAlpha(alpha, duration: duration)
            }
        }
    }

    private func setMenuBarOverlayAlpha(_ alpha: CGFloat, duration: TimeInterval) {
        guard let backgroundView = menuBarCoverWindow?.contentView as? BlurredBackgroundView else { return }
        guard abs(alpha - menuBarOverlayAlpha) > 0.001 else { return }
        menuBarOverlayAlpha = alpha
        if duration <= 0 {
            backgroundView.setVeilAlpha(alpha)
        } else {
            backgroundView.animateVeilAlpha(to: alpha, duration: duration)
        }
    }

    private func installSettingsObservation() {
        settingsCancellable = settings.$theme
            .combineLatest(settings.$language, settings.$systemLanguage)
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _, _ in
                self?.scheduleLocalizedChromeRefresh()
            }
    }

    private func scheduleLocalizedChromeRefresh() {
        guard !settingsRefreshScheduled else { return }
        settingsRefreshScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.settingsRefreshScheduled = false
            self.refreshLocalizedChrome()
        }
    }

    private func refreshLocalizedChrome() {
        settingsWindow?.title = settings.text(.settingsTitle)
        let appearance = settings.theme.appearance
        settingsWindow?.appearance = appearance
        statusMenuWindow?.appearance = appearance
        panel.appearance = appearance
        menuBarCoverWindow?.appearance = appearance
    }

    private func installApplicationDirectoryMonitor() {
        appDirectoryMonitor.onChange = { [weak self] in
            guard let self else { return }

            log("🟡 application directory changed; refreshing catalog")
            Task {
                await self.viewModel.refreshCatalog(force: true)
            }
        }

        appDirectoryMonitor.start()

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didMountNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.viewModel.refreshCatalog(force: true)
            }
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didUnmountNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.viewModel.refreshCatalog(force: true)
            }
        }
    }

    private func invocationScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first {
            NSMouseInRect(mouse, $0.frame, false)
        }
    }
}
