//
//  AppDelegate.swift
//  OrbitPad
//
//  App lifecycle, status item, hotkey wiring, panel presentation, and global
//  keyboard event forwarding.
//

import AppKit
import Combine
import OSLog
import SwiftUI

// NOTE: This type is instantiated manually in main.swift (we removed the
// storyboard, so `@main`/NSApplicationMain would not wire up the delegate on
// its own). Do NOT add `@main` here — main.swift owns the entry point.

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {

    // MARK: - Owned objects

    private lazy var viewModel = OrbitPadViewModel()
    private lazy var settings = AppSettings()
    private lazy var panel: OrbitPadPanel = {
        let host = NSHostingView(
            rootView: OrbitPadRootView(viewModel: viewModel) { [weak self] in
                self?.showSettingsWindow()
            }
            .environmentObject(settings)
        )
        host.sizingOptions = []
        return OrbitPadPanel(content: host, backdrop: settings.launcherAppearance)
    }()
    private let hotCorner = HotCornerMonitor()
    private var dockBadgeSubscription: AnyCancellable?
    private var cornerSubscription: AnyCancellable?
    private let dismissalMonitor = PanelDismissalMonitor()
    private let appDirectoryMonitor = ApplicationDirectoryMonitor()
    private var statusItem: NSStatusItem?
    private var statusPressMonitor: Any?
    private var statusInteraction = StatusItemInteraction()
    private var lastDismissalTime: TimeInterval = -.infinity
    private var iconSizeCancellable: AnyCancellable?
    private var settingsWindow: NSWindow?
    private var settingsPendingDismissal = false
    private var pinchDirection: TrackpadGestureAction?
    private var ignorePinchUntilLift = false
    private var localKeyMonitor: Any?
    private var flagsMonitor: Any?
    private var bootstrapTask: Task<Void, Never>?
    private var isBootstrapped = false
    private var pendingPresentAfterBootstrap = false
    private var settingsCancellable: AnyCancellable?
    private var statusItemVisibilityCancellable: AnyCancellable?
    private var dockModeCancellable: AnyCancellable?
    private var workspaceLaunchObserver: NSObjectProtocol?
    private var workspaceActivationObserver: NSObjectProtocol?
    private var settingsRefreshScheduled = false
    private var lastExternalApplication = NSWorkspace.shared.menuBarOwningApplication
        ?? NSWorkspace.shared.frontmostApplication
    private var pendingMenuBarOwner: NSRunningApplication?
    private var panelMenuOwner: NSRunningApplication?
    private var dockReturnOwner: NSRunningApplication? {
        didSet {
            dockReturnExpiry?.cancel()
            dockReturnExpiry = nil
        }
    }
    private var dockReturnExpiry: Task<Void, Never>?
    private var shouldAutomaticallyPresentOnLaunch = true

    private lazy var settingsActions = SettingsActions(
        openLauncher: { [weak self] in self?.presentPanel() },
        refreshApplications: { [weak self] in
            guard let self else { return false }
            await self.bootstrapTask?.value
            await self.viewModel.refreshCatalog()
            return true
        },
        resetLayout: { [weak self] in
            guard let self else { return false }
            await self.bootstrapTask?.value
            try await self.viewModel.resetToDefaultLayout()
            return true
        }
    )

    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "LaunchSpace", category: "Application")

    // MARK: - Launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        // LSBackgroundOnly prevents an activation before the reopen event.
        // Create AppKit windows while UI is enabled, including in the test host.
        if NSApp.activationPolicy() == .prohibited {
            NSApp.setActivationPolicy(.accessory)
        }
        if Self.isUnitTestHost {
            shouldAutomaticallyPresentOnLaunch = false
            return
        }
        logger.debug("Application launched")
        NSApp.appearance = settings.theme.appearance
        settings.launcherAppearance.refresh(on: NSScreen.main)
        UserDefaults.standard.removeObject(forKey: "OrbitPad.demoDockEnabled")
        installMainMenu()
        updateStatusItemVisibility(settings.showMenuBarIcon)
        _ = panel
        applyDockMode(background: settings.runInBackground)
        DockShortcutStore.shared.pinOnceIfNeeded(background: settings.runInBackground)
        installSettingsObservation()
        installKeyForwarding()
        installNotifications()
        installWorkspaceActivationObserver()
        installApplicationDirectoryMonitor()

        HotkeyService.shared.onDiagnostic = { [weak self] message in
            self?.logger.debug("Hotkey: \(message)")
        }
        HotkeyService.shared.onToggle = { [weak self] in self?.togglePanel() }
        HotkeyService.shared.start(initial: settings.activeHotkey)
        settings.refreshGlobalShortcutRegistration()
        TrackpadGestureService.shared.onMotion = { [weak self] in self?.handlePinch($0) }
        TrackpadGestureService.shared.onStatusChange = { [weak self] status in
            self?.settings.updateTrackpadServiceStatus(status)
        }
        TrackpadGestureService.shared.start(preset: settings.effectiveTrackpadGesture)
        settings.updateTrackpadServiceStatus(TrackpadGestureService.shared.currentStatus())

        // Background scan starts immediately. The first presentation waits for
        // this to finish so the opening animation does not fight page creation.
        bootstrapTask = Task { [weak self] in
            guard let self else { return }
            // Size the first renditions before reading the saved layout. Doing
            // this at presentation would discard smaller icons already loaded.
            if let screen = invocationScreen() ?? NSScreen.main {
                viewModel.updateGeometry(forPanel: LauncherLayout.frame(on: screen).size,
                                         iconSize: settings.iconSize)
            }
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
            guard self?.shouldAutomaticallyPresentOnLaunch == true else { return }
            self?.presentPanel()
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let route = urls.first(where: { $0.scheme?.lowercased() == "launchspace" }) else {
            return
        }

        shouldAutomaticallyPresentOnLaunch = false
        switch route.host?.lowercased() {
        case "settings":
            if route.path != "/activate" { showSettingsWindow() }
        case "open":
            if route.path != "/activate" { presentPanel() }
        default:
            break
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        dockBadgeSubscription?.cancel()
        DockBadgeStore.shared.setVisible(false)
        cornerSubscription?.cancel()
        hotCorner.configure(.disabled)
        dismissalMonitor.stop()
        bootstrapTask?.cancel()
        HotkeyService.shared.stop()
        TrackpadGestureService.shared.stop()
        if let monitor = localKeyMonitor { NSEvent.removeMonitor(monitor) }
        if let monitor = flagsMonitor { NSEvent.removeMonitor(monitor) }
        settingsCancellable?.cancel()
        statusItemVisibilityCancellable?.cancel()
        removeStatusPressMonitor()
        dockModeCancellable?.cancel()
        iconSizeCancellable?.cancel()
        if let workspaceLaunchObserver { NSWorkspace.shared.notificationCenter.removeObserver(workspaceLaunchObserver) }
        if let workspaceActivationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceActivationObserver)
        }
        appDirectoryMonitor.stop()
        LayoutRepository.shared.flush()
    }

    func applicationDidResignActive(_ notification: Notification) {
        // Returning the menu bar after a Dock launch is an expected deactivation.
        if let expected = pendingMenuBarOwner {
            // Workspace and AppKit notifications can arrive in either order.
            DispatchQueue.main.async { [weak self] in
                guard let self, pendingMenuBarOwner === expected, expected.ownsMenuBar else { return }
                finishMenuBarHandoff(owner: expected)
            }
            return
        }
        // Do not steal focus back if the user moved on during the initial scan.
        shouldAutomaticallyPresentOnLaunch = false
        pendingPresentAfterBootstrap = false
        if panel.isVisible, panel.attachedSheet == nil {
            // Ending status-item tracking can deactivate LaunchSpace without
            // changing the user's foreground application.
            if let owner = panelMenuOwner,
               owner.processIdentifier == NSWorkspace.shared.menuBarOwningApplication?.processIdentifier {
                return
            }
            dismissPanel()
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        // Dock activation can arrive on either side of the reopen Apple event.
        if dockReturnOwner != nil {
            returnDockActivationIfNeeded()
            return
        }
        if isBootstrapped && (panel.isClosing || panel.isVisible) { return }
        settings.refreshGlobalShortcutRegistration()
        settings.refreshSystemTrackpadGestureConflict()
        settings.refreshTrackpadServiceIfNeeded()
        if settingsWindow?.isVisible == true {
            settings.refreshLaunchAtLoginStatus()
        }
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    private static var isUnitTestHost: Bool {
        let environment = ProcessInfo.processInfo.environment
        guard let testBundlePath = environment["XCTestBundlePath"] else { return false }
        return testBundlePath.contains("launchpadTests.xctest")
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard panel.attachedSheet == nil else { return false }
        shouldAutomaticallyPresentOnLaunch = false
        let intent = DockReopenIntent.resolve(visible: panel.isVisible, closing: panel.isClosing,
                                             pending: hasPendingPresentation,
                                             outsidePress: dismissalMonitor.consumeDockPress())
        switch intent {
        case .show:
            // A regular Dock tile can activate us before this callback.
            // Start the handoff in this event, before rendering the panel.
            presentPanel()
        case .hide, .alreadyDismissing:
            // The external mouse-down may have started the exact same fade.
            // Never reverse it, and never change app ownership mid-animation.
            dockReturnOwner = sender.activationPolicy() == .prohibited
                ? nil : (pendingMenuBarOwner ?? panelMenuOwner)
            pendingPresentAfterBootstrap = false
            if intent == .hide { dismissPanel() }
            returnDockActivationIfNeeded()
        }
        return false
    }

    private func returnDockActivationIfNeeded() {
        guard let previous = dockReturnOwner else { return }
        let current = NSRunningApplication.current
        let switched = NSWorkspace.shared.menuBarOwningApplication.map {
            $0.processIdentifier != current.processIdentifier && $0.processIdentifier != previous.processIdentifier
        } ?? false
        let action = DockActivationAction.resolve(
            panelOnScreen: panel.isClosing || panel.isVisible,
            settingsKey: settingsWindow?.isKeyWindow == true,
            ownerAvailable: !previous.isHidden && !previous.isTerminated,
            launcherActive: current.isActive || current.ownsMenuBar,
            switchedElsewhere: switched
        )
        switch action {
        case .waitForDismissal:
            return
        case .cancel:
            dockReturnOwner = nil
        case .waitForActivation:
            // A late didBecomeActive belongs to this click only. A new
            // presentation or request invalidates the old expiry task.
            guard dockReturnExpiry == nil else { return }
            dockReturnExpiry = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(NSEvent.doubleClickInterval)) }
                catch { return }
                guard !Task.isCancelled else { return }
                self?.dockReturnOwner = nil
            }
        case .restore:
            dockReturnOwner = nil
            NSApp.yieldActivation(to: previous)
            if !previous.activate(from: current, options: []) {
                logger.debug("Previous application declined Dock activation handoff")
            }
        }
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()

        let settingsItem = NSMenuItem(
            title: settings.text(.settings),
            action: #selector(showSettingsWindow),
            keyEquivalent: ""
        )
        settingsItem.target = self
        menu.addItem(settingsItem)
        return menu
    }

    private func installMainMenu() {
        let menu = NSMenu()
        let application = NSMenu()
        menu.addItem(withTitle: "LaunchSpace", action: nil, keyEquivalent: "").submenu = application
        application.addItem(withTitle: settings.text(.settings), action: #selector(showSettingsWindow), keyEquivalent: ",").target = self
        application.addItem(.separator())
        application.addItem(withTitle: settings.text(.quit), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        NSApp.mainMenu = menu
    }

    // MARK: - Status item

    private func installStatusItem() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let button = item.button
        if let sourceImage = NSApp.applicationIconImage,
           let statusImage = sourceImage.copy() as? NSImage {
            statusImage.size = NSSize(width: 20, height: 20)
            statusImage.isTemplate = false
            button?.image = statusImage
        }
        button?.imageScaling = .scaleProportionallyDown
        button?.imagePosition = .imageOnly
        button?.setAccessibilityLabel("LaunchSpace")
        button?.target = self
        button?.action = #selector(handleStatusItemClick(_:))
        // Present only once the button has finished tracking the click.
        // Resolve the intent on mouse-down so a transient resignation cannot
        // turn a request to close into a second request to open.
        button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusPressMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self, weak button] event in
            guard let self else { return event }
            if PanelDismissalMonitor.hitsStatusItem(event, window: button?.window) {
                statusInteraction.begin(at: event.timestamp, visible: panel.isVisible, closing: panel.isClosing,
                                        pending: pendingMenuBarOwner != nil || pendingPresentAfterBootstrap,
                                        lastDismissal: lastDismissalTime)
            } else {
                statusInteraction.cancelPress()
            }
            return event
        }
        statusItem = item
    }

    private func removeStatusPressMonitor() {
        if let statusPressMonitor { NSEvent.removeMonitor(statusPressMonitor) }
        statusPressMonitor = nil
        statusInteraction = StatusItemInteraction()
    }

    private func updateStatusItemVisibility(_ isVisible: Bool) {
        if isVisible {
            installStatusItem()
            return
        }

        guard let statusItem else { return }
        removeStatusPressMonitor()
        NSStatusBar.system.removeStatusItem(statusItem)
        self.statusItem = nil
    }

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        shouldAutomaticallyPresentOnLaunch = false
        guard let event = NSApp.currentEvent else { togglePanel(); return }
        if event.type != .rightMouseUp && !event.modifierFlags.contains(.control) {
            // Keyboard and accessibility actions don't need a mouse press.
            guard event.type == .leftMouseUp || event.type == .leftMouseDown else { togglePanel(); return }
            let release = event.timestamp
            switch statusInteraction.release(at: release) {
            case .open:
                // Leave AppKit's button action before taking panel focus.
                DispatchQueue.main.async { [weak self] in
                    guard let self, statusInteraction.consumeOpen(at: release) else { return }
                    presentPanel()
                }
            case .close:
                pendingPresentAfterBootstrap = false
                dismissPanel(statusRelease: release)
            case .ignore:
                break
            }
            return
        }

        statusInteraction.cancelPress()
        dismissPanel()
        let menu = NSMenu()
        menu.addItem(withTitle: settings.text(.openOrbitPad), action: #selector(presentPanel), keyEquivalent: "").target = self
        menu.addItem(withTitle: settings.text(.settings), action: #selector(showSettingsWindow), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: settings.text(.quit), action: #selector(quitFromStatusMenu(_:)), keyEquivalent: "q").target = self
        Self.popUpStatusMenu(menu, from: sender, theme: settings.theme)
    }

    // AppKit automatically adds an icon to menu items using terminate: directly.
    @objc private func quitFromStatusMenu(_ sender: NSMenuItem) {
        NSApp.terminate(sender)
    }

    static func popUpStatusMenu(_ menu: NSMenu, from button: NSStatusBarButton, theme: AppSettings.Theme) {
        guard let window = button.window else { return }
        let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
        let anchor = statusMenuAnchor(button: frame, bar: window.frame, visibleTop: window.screen?.visibleFrame.maxY)
        // The status button can inherit a different appearance from the menu
        // bar wallpaper. The popup should match the launcher's theme instead.
        menu.appearance = theme.appearance ?? NSApp.effectiveAppearance
        button.highlight(true)
        defer { button.highlight(false) }
        menu.popUp(positioning: nil, at: anchor, in: nil)
    }

    static func statusMenuAnchor(button: NSRect, bar: NSRect, visibleTop: CGFloat?) -> NSPoint {
        // Screen coordinates increase upwards. With an auto-hidden menu bar,
        // the visible frame can extend above the bottom of the revealed button.
        // AppKit places the menu's top padding above the content anchor.
        let paddingAndGap: CGFloat = 7
        let bottom = min(button.minY, bar.minY, visibleTop ?? bar.minY)
        return NSPoint(x: button.minX, y: bottom - paddingAndGap)
    }

    @objc private func showSettingsWindow() {
        dockReturnOwner = nil
        guard panel.attachedSheet == nil else { return }
        statusInteraction.cancelOpen()
        shouldAutomaticallyPresentOnLaunch = false
        pendingPresentAfterBootstrap = false
        pendingMenuBarOwner = nil
        // Ordering out the nonactivating panel restores the previous app's
        // focus. Finish that handoff first, including a fade already in flight.
        if panel.isVisible || panel.isClosing {
            settingsPendingDismissal = true
            dismissPanel()
            return
        }
        settingsPendingDismissal = false
        applyDockMode(background: settings.runInBackground, openingSettings: true)
        settings.refreshLaunchAtLoginStatus()
        settings.refreshSystemTrackpadGestureConflict()
        settings.refreshTrackpadServiceIfNeeded()
        settings.refreshGlobalShortcutRegistration()
        if let settingsWindow {
            refreshLocalizedChrome()
            LauncherActivation.bringSettingsForward(settingsWindow)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: SettingsView.defaultSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        // Settings opens on request. Titled windows otherwise opt into AppKit restoration.
        window.isRestorable = false
        window.collectionBehavior.insert(.moveToActiveSpace)
        window.title = settings.text(.settings)
        window.appearance = settings.theme.appearance
        window.isReleasedWhenClosed = false
        window.delegate = self
        let toolbar = NSToolbar(identifier: "LaunchSpace.Preferences")
        window.toolbar = toolbar
        window.toolbarStyle = .unified
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.contentMinSize = SettingsView.minimumSize
        let host = NSHostingView(rootView: SettingsView(settings: settings, actions: settingsActions))
        host.sizingOptions = []
        window.contentView = host
        window.center()

        settingsWindow = window
        LauncherActivation.bringSettingsForward(window)
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === settingsWindow else { return }
        DockShortcutStore.shared.settingsWindowVisible = window.occlusionState.contains(.visible)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === settingsWindow else { return }
        DockShortcutStore.shared.settingsWindowVisible = false
        // Wait until orderOut finishes. A new Settings request takes precedence.
        DispatchQueue.main.async { [weak self] in
            guard let self, settingsWindow?.isVisible != true else { return }
            applyDockMode(background: settings.runInBackground)
        }
    }

    private func applyDockMode(background: Bool, openingSettings: Bool = false) {
        let policy = LauncherActivation.policy(
            background: background, settingsOpen: openingSettings || settingsWindow?.isVisible == true
        )
        guard NSApp.activationPolicy() != policy else { return }
        let restoreSettings = settingsWindow?.isKeyWindow == true
        guard NSApp.setActivationPolicy(policy) else {
            logger.error("Could not change the Dock activation policy")
            let actualBackground = NSApp.activationPolicy() != .regular
            if actualBackground != background { settings.runInBackground = actualBackground }
            return
        }
        // Changing policy can temporarily deactivate the settings window.
        if restoreSettings {
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = settingsWindow, window.isVisible else { return }
                LauncherActivation.bringSettingsForward(window)
            }
        }
    }

    // MARK: - Panel

    private func handlePinch(_ motion: PinchMotion?) {
        guard let motion else {
            if pinchDirection == .show { dismissPanel() }
            else if pinchDirection == .hide { panel.restoreAfterPinch() }
            pinchDirection = nil
            ignorePinchUntilLift = false
            return
        }
        defer { if motion.finished { ignorePinchUntilLift = false } }
        guard !ignorePinchUntilLift else { return }
        if pinchDirection == nil {
            guard isBootstrapped else {
                if motion.finished && motion.commits { pendingPresentAfterBootstrap = motion.direction == .show }
                return
            }
            guard !panel.isClosing, !panel.isPresenting, panel.attachedSheet == nil,
                  !settingsPendingDismissal, pendingMenuBarOwner == nil,
                  !viewModel.hasActiveDrag, NSApp.modalWindow == nil, NSEvent.pressedMouseButtons == 0,
                  (motion.direction == .show) != panel.isVisible else {
                ignorePinchUntilLift = true
                return
            }
            // Coalesced flicks use the same release curve as longer gestures.
            if motion.finished && !motion.commits { return }
            if motion.direction == .show {
                guard let screen = invocationScreen() ?? NSScreen.main else { return }
                dockReturnOwner = nil
                shouldAutomaticallyPresentOnLaunch = false
                preparePanel(on: screen)
                monitorPanelDismissal()
            }
            pinchDirection = motion.direction
        }
        guard pinchDirection == motion.direction else { return }
        panel.followPinch(visibility: motion.visibility)
        guard motion.finished else { return }
        pinchDirection = nil
        switch (motion.direction, motion.commits) {
        case (.show, true): showLauncherPanel()
        case (.hide, false): panel.restoreAfterPinch()
        case (.show, false), (.hide, true): dismissPanel()
        }
    }

    private var hasPendingPresentation: Bool {
        statusInteraction.hasQueuedOpen || pendingMenuBarOwner != nil || pendingPresentAfterBootstrap
    }

    @objc func togglePanel() {
        shouldAutomaticallyPresentOnLaunch = false
        if hasPendingPresentation || (panel.isVisible && !panel.isClosing) {
            pendingPresentAfterBootstrap = false
            dismissPanel()
        } else {
            presentPanel()
        }
    }

    @objc func presentPanel() {
        settingsPendingDismissal = false
        dockReturnOwner = nil
        guard isBootstrapped else {
            pendingPresentAfterBootstrap = true
            return
        }
        guard pendingMenuBarOwner == nil else { return }
        if let pinchDirection {
            self.pinchDirection = nil
            ignorePinchUntilLift = true
            if pinchDirection == .show { showLauncherPanel() }
            else { panel.restoreAfterPinch() }
            return
        }
        guard !panel.isVisible || panel.isClosing else {
            focusVisiblePanel()
            return
        }
        let current = NSRunningApplication.current
        if let owner = NSWorkspace.shared.menuBarOwningApplication ?? NSWorkspace.shared.frontmostApplication,
           owner.processIdentifier != current.processIdentifier {
            lastExternalApplication = owner
        }
        // An accessory can be frontmost while the old app still owns the menu.
        if current.isActive, settingsWindow?.isKeyWindow != true,
           let previous = lastExternalApplication,
           previous.processIdentifier != current.processIdentifier,
           !previous.isTerminated, !previous.isHidden {
            // A cold launch or Dock click can activate our regular app before
            // the panel exists. Finish that handoff before taking keyboard focus.
            pendingMenuBarOwner = previous
            NSApp.yieldActivation(to: previous)
            if previous.activate(from: .current, options: []) {
                // An accepted activation request may still produce no notification.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                    guard let self, pendingMenuBarOwner === previous else { return }
                    finishMenuBarHandoff(owner: NSWorkspace.shared.menuBarOwningApplication)
                }
                return
            }
            pendingMenuBarOwner = nil
        }
        showLauncherPanel()
    }

    private func finishMenuBarHandoff(owner: NSRunningApplication?) {
        guard let expected = pendingMenuBarOwner else { return }
        pendingMenuBarOwner = nil
        // Respect an intervening switch to a different application.
        if let owner, owner.processIdentifier != expected.processIdentifier,
           owner.processIdentifier != NSRunningApplication.current.processIdentifier { return }
        showLauncherPanel()
    }

    private func preparePanel(on screen: NSScreen) {
        hotCorner.synchronize()
        viewModel.updateHighlights()
        layoutPanel(on: screen)
        IconCache.shared.preloadAsync(pages: viewModel.pages, around: viewModel.currentPage)
        DockBadgeStore.shared.setVisible(true)
        // Clear the last search and edit state before a preview becomes visible.
        NotificationCenter.default.post(name: .orbitPadWillPresentPanel, object: nil)
    }

    private func showLauncherPanel() {
        // Capture ownership once per presentation. By the time Dock sends
        // reopen, the menu bar may already belong to LaunchSpace.
        panelMenuOwner = nil
        if settingsWindow?.isKeyWindow != true {
            panelMenuOwner = [NSWorkspace.shared.menuBarOwningApplication, lastExternalApplication]
                .compactMap { $0 }.first {
                    $0.processIdentifier != NSRunningApplication.current.processIdentifier &&
                        !$0.isTerminated && !$0.isHidden
                }
        }
        // A committed pinch already has its screen, content and initial focus
        // state. Repeating preparation here would move or reset it on release.
        if !panel.isTrackingPinch {
            guard let screen = invocationScreen() ?? NSScreen.main ?? panel.screen else {
                logger.error("No screen available for launcher")
                return
            }
            preparePanel(on: screen)
        }
        Task { await viewModel.refreshForPresentation() }
        panel.present { [weak self] in
            self?.focusVisiblePanel()
            self?.offerLaunchAtLoginIfNeeded()
        }
        // Status menu tracking can temporarily take keyboard focus.
        DispatchQueue.main.async { [weak self] in self?.focusVisiblePanel() }
        monitorPanelDismissal()
        logger.debug("Presented launcher at \(NSStringFromRect(self.panel.frame))")
    }

    private func monitorPanelDismissal() {
        dismissalMonitor.start(panel: panel, statusButton: statusItem?.button,
                               restoreFocus: { [weak self] in self?.focusVisiblePanel() },
                               dismiss: { [weak self] in self?.dismissPanel() })
    }

    private func focusVisiblePanel() {
        guard isBootstrapped, panel.isVisible, !panel.isClosing, !panel.isKeyWindow, !panel.isTrackingPinch,
              panel.attachedSheet == nil, NSApp.keyWindow?.parent !== panel, !NSApp.isHidden else { return }
        if let owner = panelMenuOwner, let current = NSWorkspace.shared.menuBarOwningApplication,
           current.processIdentifier != owner.processIdentifier,
           current.processIdentifier != NSRunningApplication.current.processIdentifier { return }
        panel.makeKey()
    }

    private func offerLaunchAtLoginIfNeeded() {
        guard settings.shouldOfferLaunchAtLogin, panel.isKeyWindow, panel.attachedSheet == nil else { return }
        let alert = NSAlert()
        alert.messageText = settings.text(.loginPromptTitle)
        alert.informativeText = settings.text(.loginPromptMessage)
        alert.addButton(withTitle: settings.text(.loginEnable))
        alert.addButton(withTitle: settings.text(.loginNotNow)).keyEquivalent = "\u{1b}"
        alert.beginSheetModal(for: panel) { [weak self] response in
            guard let self else { return }
            guard response == .alertFirstButtonReturn else {
                settings.declineLoginOffer()
                return
            }
            settings.setLaunchAtLogin(true)
            if settings.launchAtLoginState != .enabled {
                DispatchQueue.main.async { [weak self] in self?.showSettingsWindow() }
            }
        }
    }

    private func layoutPanel(on screen: NSScreen) {
        settings.launcherAppearance.refresh(on: screen)
        let frame = LauncherLayout.frame(on: screen)
        viewModel.updateGeometry(forPanel: frame.size, iconSize: settings.iconSize)
        panel.resize(to: frame)
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        hotCorner.updateScreens()
        guard panel.isVisible, !panel.isClosing,
              let screen = panel.screen ?? invocationScreen() ?? NSScreen.main else { return }
        layoutPanel(on: screen)
    }

    func dismissPanel(statusRelease: TimeInterval? = nil) {
        statusInteraction.cancelOpen()
        pendingMenuBarOwner = nil
        guard panel.isVisible, !panel.isClosing, panel.attachedSheet == nil else { return }
        if pinchDirection != nil {
            pinchDirection = nil
            ignorePinchUntilLift = true
        }
        // AppKit may deliver a second physical press while the first release
        // is still queued. Compare input times, not main-thread processing time.
        lastDismissalTime = statusRelease ?? ProcessInfo.processInfo.systemUptime
        hotCorner.synchronize()
        dismissalMonitor.stop()
        NotificationCenter.default.post(name: .orbitPadWillDismissPanel, object: nil)
        // Ordering out a nonactivating panel returns keyboard focus to macOS.
        panel.dismiss { [weak self] in
            guard let self else { return }
            DockBadgeStore.shared.setVisible(false)
            NotificationCenter.default.post(name: .orbitPadDidDismissPanel, object: nil)
            if settingsPendingDismissal {
                showSettingsWindow()
            } else {
                returnDockActivationIfNeeded()
            }
        }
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
        // AppKit handles Escape while the pointer is over a drop destination.
        if panel.exportingApplication { return false }
        // Capture before app menu equivalents such as ⌘W and ⌘, can fire.
        if let recorder = (event.window ?? NSApp.keyWindow)?.firstResponder as? ShortcutRecorderButton,
           recorder.isRecording {
            recorder.keyDown(with: event)
            return true
        }

        let commandOnly = event.modifierFlags.contains(.command)
            && event.modifierFlags.intersection([.option, .control, .shift]).isEmpty

        if commandOnly, event.keyCode == 12 {
            NSApp.terminate(nil)
            return true
        }

        if commandOnly, event.keyCode == 43 {
            showSettingsWindow()
            return true
        }

        if event.keyCode == 13,
           commandOnly,
           settingsWindow?.isKeyWindow == true {
            settingsWindow?.performClose(nil)
            return true
        }

        return LauncherKeyboard(viewModel: viewModel, settings: settings)
            .handle(event, in: panel, commandOnly: commandOnly, dismiss: { self.dismissPanel() })
    }

    private func handleFlagsChanged(_ event: NSEvent) {
        let editing = panel.isKeyWindow && !panel.isClosing && event.modifierFlags.contains(.option)
        if viewModel.isEditing != editing { viewModel.isEditing = editing }
    }

    private func installNotifications() {
        NotificationCenter.default.addObserver(
            forName: .orbitPadDismissPanel,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.dismissPanel() }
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
    }

    private func installWorkspaceActivationObserver() {
        workspaceLaunchObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let id = app.bundleIdentifier, app.activationPolicy != .prohibited else { return }
            let countLaunch = app.activationPolicy == .regular
            Task { @MainActor [weak self] in
                if countLaunch { self?.viewModel.recordLaunch(id: id, source: .workspace) }
                else { self?.viewModel.recordActivation(id: id) }
            }
        }
        workspaceActivationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey]
                    as? NSRunningApplication,
                  application.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
                return
            }
            MainActor.assumeIsolated {
                guard let self else { return }
                if let id = application.bundleIdentifier { self.viewModel.recordActivation(id: id) }
                guard application.ownsMenuBar else { return }
                let previous = self.lastExternalApplication
                self.lastExternalApplication = application
                if self.dockReturnOwner?.processIdentifier != application.processIdentifier {
                    self.dockReturnOwner = nil
                }
                if let expected = self.pendingMenuBarOwner {
                    if application.processIdentifier != expected.processIdentifier {
                        self.pendingMenuBarOwner = nil
                    } else if !NSRunningApplication.current.isActive {
                        self.finishMenuBarHandoff(owner: application)
                    }
                } else if let previous, previous.processIdentifier != application.processIdentifier,
                          self.isBootstrapped, self.panel.isVisible, !self.panel.isClosing,
                          self.panelMenuOwner?.processIdentifier != application.processIdentifier {
                    // A nonactivating panel may not get applicationDidResignActive on Cmd-Tab.
                    self.dismissPanel()
                }
            }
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

        iconSizeCancellable = settings.$iconSize
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] size in
                guard let self, panel.isVisible, !panel.isClosing else { return }
                viewModel.updateGeometry(forPanel: panel.frame.size, iconSize: size)
            }

        dockBadgeSubscription = settings.$showDockBadges
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { DockBadgeStore.shared.setEnabled($0) }

        hotCorner.onTrigger = { [weak self] in
            guard let self, !hasPendingPresentation, !settingsPendingDismissal, NSApp.modalWindow == nil,
                  panel.attachedSheet == nil, pinchDirection == nil, !panel.exportingApplication else { return }
            togglePanel()
        }
        cornerSubscription = settings.$hotCorner.removeDuplicates().sink { [weak self] in
            self?.hotCorner.configure($0)
        }

        dockModeCancellable = settings.$runInBackground
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] background in
                guard let self else { return }
                applyDockMode(background: background)
                DockShortcutStore.shared.pinOnceIfNeeded(background: settings.runInBackground)
            }

        statusItemVisibilityCancellable = settings.$showMenuBarIcon
            .removeDuplicates()
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] isVisible in
                self?.updateStatusItemVisibility(isVisible)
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
        installMainMenu()
        settingsWindow?.title = settings.text(.settings)
        let appearance = settings.theme.appearance
        NSApp.appearance = appearance
        settingsWindow?.appearance = appearance
        panel.appearance = appearance
    }

    private func installApplicationDirectoryMonitor() {
        appDirectoryMonitor.onChange = { [weak self] in
            guard let self else { return }

            logger.debug("Application directory changed")
            Task {
                await self.viewModel.refreshCatalog()
            }
        }

        appDirectoryMonitor.start()

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didMountNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.appDirectoryMonitor.start()
                await self?.viewModel.refreshCatalog()
            }
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didUnmountNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.appDirectoryMonitor.start()
                await self?.viewModel.refreshCatalog()
            }
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.settings.refreshSystemTrackpadGestureConflict()
                TrackpadGestureService.shared.restartAfterWake(
                    preset: self.settings.effectiveTrackpadGesture
                )
                self.settings.updateTrackpadServiceStatus(
                    TrackpadGestureService.shared.currentStatus()
                )
                self.appDirectoryMonitor.start()
                await self.viewModel.refreshCatalog()
            }
        }
    }

    private func invocationScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        let screens = NSScreen.screens
        return screens.first { $0.frame.contains(mouse) } ?? screens.first {
            $0.frame.insetBy(dx: -0.5, dy: -0.5).contains(mouse)
        }
    }
}
