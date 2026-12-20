import AppKit
import SwiftUI
import XCTest
@testable import OrbitPad

@MainActor
final class PanelPresentationTests: XCTestCase {
    func testTypeToSearchLeavesCommandsNavigationAndEditingKeysAlone() throws {
        func starts(_ text: String, flags: NSEvent.ModifierFlags = []) throws -> Bool {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil, characters: text,
                charactersIgnoringModifiers: text, isARepeat: false, keyCode: 0))
            return LauncherKeyboard.startsSearch(event)
        }
        XCTAssertTrue(try starts("b"))
        XCTAssertTrue(try starts("备"))
        XCTAssertTrue(try starts("S", flags: .shift))
        for value in ["", " ", "\t", "\r", "\u{7F}", "\u{F702}", "\u{F707}"] {
            XCTAssertFalse(try starts(value))
        }
        for modifier in [NSEvent.ModifierFlags.command, .control, .option, .function] {
            XCTAssertFalse(try starts("s", flags: modifier))
        }
    }

    func testIconLongPressConsumesMouseUpAndNextClickStillWorks() async throws {
        let geometry = GridGeometry.resolve(forPanel: CGSize(width: 846, height: 592))
        let app = AppItem(bundleIdentifier: "test.icon", displayName: "Test",
                          bundleURL: Bundle.main.bundleURL, isSystemApp: false)
        var clicks = 0
        var holds = 0
        let icon = AppIconView(
            item: .app(app), geometry: geometry, isEditing: false, isSelected: false,
            phase: 0, isDropTarget: false, isFolderMergeCandidate: false, isFolderMergeTarget: false,
            launchPhase: .idle, launchingItemId: nil, onClick: { clicks += 1 },
            onShowInFinder: {}, onRemove: {}, onDeleteRequest: {},
            onBeginEditing: { holds += 1 }
        ).environmentObject(IconCache.shared).environmentObject(AppSettings())
        let frame = CGRect(x: 0, y: 0, width: geometry.cellWidth, height: geometry.itemHeight)
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.contentView = NSHostingView(rootView: icon)
        panel.ignoresMouseEvents = true
        panel.alphaValue = 0
        panel.orderBack(nil)
        defer { panel.orderOut(nil) }
        let point = CGPoint(x: frame.midX, y: frame.height - geometry.verticalPadding - geometry.iconSize / 2)
        func send(_ type: NSEvent.EventType) throws {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            panel.sendEvent(event)
        }
        try await Task.sleep(for: .milliseconds(100))
        try send(.leftMouseDown)
        try await Task.sleep(for: .milliseconds(525))
        XCTAssertEqual(holds, 1)
        try send(.leftMouseUp)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(clicks, 0)
        try send(.leftMouseDown)
        try send(.leftMouseUp)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(clicks, 1)
        XCTAssertEqual(holds, 1)
    }

    func testFolderKeepsHiddenSearchOutOfKeyboardFocusLoop() throws {
        let model = OrbitPadViewModel()
        let host = NSHostingView(rootView: OrbitPadRootView(viewModel: model, onOpenSettings: {})
            .environmentObject(AppSettings()))
        host.sizingOptions = []
        let panel = OrbitPadPanel(content: host)
        panel.resize(to: CGRect(x: 0, y: 0, width: 960, height: 540))
        func searchField(in view: NSView) -> NSTextField? {
            if let field = view as? NSTextField, field.isEditable { return field }
            return view.subviews.lazy.compactMap(searchField).first
        }
        func searchEnabled() throws -> Bool {
            host.layoutSubtreeIfNeeded()
            return try XCTUnwrap(searchField(in: host)).isEnabled
        }
        XCTAssertTrue(try searchEnabled())
        let folder = FolderItem(name: "Utilities", children: [])
        model.openFolderItem(folder)
        model.beginFolderRename(folder.id)
        model.endFolderRename()
        XCTAssertFalse(try searchEnabled())
        model.closeFolder()
        XCTAssertTrue(try searchEnabled())
    }

    func testDockClickCannotReverseAnOutsidePressOrInFlightDismissal() {
        XCTAssertEqual(DockReopenIntent.resolve(visible: true, closing: false, pending: false, outsidePress: false), .hide)
        XCTAssertEqual(DockReopenIntent.resolve(visible: true, closing: true, pending: false, outsidePress: false), .alreadyDismissing)
        XCTAssertEqual(DockReopenIntent.resolve(visible: false, closing: false, pending: false, outsidePress: true), .alreadyDismissing)
        XCTAssertEqual(DockReopenIntent.resolve(visible: false, closing: false, pending: false, outsidePress: false), .show)
        XCTAssertEqual(DockReopenIntent.resolve(visible: false, closing: false, pending: true, outsidePress: false), .hide)
    }

    func testDockActivationCanPrecedeOrFollowTheFade() {
        func action(onScreen: Bool, active: Bool, settings: Bool = false,
                    available: Bool = true, switched: Bool = false) -> DockActivationAction {
            DockActivationAction.resolve(panelOnScreen: onScreen, settingsKey: settings, ownerAvailable: available,
                                         launcherActive: active, switchedElsewhere: switched)
        }
        XCTAssertEqual(action(onScreen: true, active: true), .waitForDismissal)
        XCTAssertEqual(action(onScreen: true, active: false), .waitForDismissal)
        XCTAssertEqual(action(onScreen: false, active: false), .waitForActivation)
        XCTAssertEqual(action(onScreen: false, active: true), .restore)
        XCTAssertEqual(action(onScreen: false, active: true, settings: true), .cancel)
        XCTAssertEqual(action(onScreen: false, active: true, available: false), .cancel)
        XCTAssertEqual(action(onScreen: false, active: true, switched: true), .cancel)
    }

    func testLauncherAcceptsKeyboardFocusWithoutActivatingItsApplication() {
        let panel = OrbitPadPanel(content: NSView())
        XCTAssertTrue(panel.styleMask.contains(.nonactivatingPanel))
        XCTAssertTrue(panel.canBecomeKey)
        XCTAssertFalse(panel.canBecomeMain)
        XCTAssertFalse(panel.becomesKeyOnlyIfNeeded)
        XCTAssertFalse(panel.hidesOnDeactivate)
    }

    func testClearGlassFillsPanelWithoutAnUnderlyingFrostedMaterial() throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let appearance = LauncherAppearance(defaults: defaults)
        appearance.material = .liquid
        let content = NSView()
        let panel = OrbitPadPanel(content: content, backdrop: appearance)
        let shell = try XCTUnwrap(panel.contentView)
        typealias GlassHost = NSHostingView<LauncherBackdrop>
        let glass = try XCTUnwrap(shell.subviews.first as? GlassHost)
        XCTAssertTrue(glass.rootView.appearance === appearance)
        let stage = try XCTUnwrap(content.superview)
        XCTAssertFalse(panel.isOpaque)
        XCTAssertFalse(shell is NSVisualEffectView)
        XCTAssertTrue(shell.subviews.last === stage)
        XCTAssertTrue(shell.layer?.masksToBounds == true)
        XCTAssertEqual(glass.rootView.radius, shell.layer?.cornerRadius)
        for size in [CGSize(width: 1440, height: 775), CGSize(width: 720, height: 980)] {
            panel.resize(to: CGRect(origin: .zero, size: size))
            XCTAssertEqual(shell.bounds.size, size)
            XCTAssertEqual(glass.frame, shell.bounds)
            XCTAssertEqual(stage.frame, shell.bounds)
        }
    }

    func testShadowAndTransparentCornersAreOutsideTheLauncher() {
        let panel = OrbitPadPanel(content: NSView())
        let frame = CGRect(x: 100, y: 140, width: 960, height: 640)
        panel.resize(to: frame)
        XCTAssertTrue(panel.hasShadow)
        XCTAssertEqual(panel.frame, frame)
        XCTAssertFalse(panel.containsContentPoint(CGPoint(x: -1, y: 200)))
        for x: CGFloat in [1, 959] {
            for y: CGFloat in [1, 639] {
                XCTAssertFalse(panel.containsContentPoint(CGPoint(x: x, y: y)))
            }
            XCTAssertTrue(panel.containsContentPoint(CGPoint(x: x, y: 320)))
        }
        XCTAssertTrue(panel.containsContentPoint(CGPoint(x: 480, y: 320)))
    }

    func testOutsidePressAndWindowlessCoordinates() throws {
        let panel = OrbitPadPanel(content: NSView())
        panel.resize(to: CGRect(x: 100, y: 140, width: 960, height: 640))
        let other = NSPanel(contentRect: panel.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        func press(_ target: NSWindow?, _ point: CGPoint) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [],
                                            timestamp: 120, windowNumber: target?.windowNumber ?? 0,
                                            context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
        }
        let point = CGPoint(x: 200, y: 200)
        let inside = try press(panel, point)
        XCTAssertTrue(PanelDismissalMonitor.belongsToPanel(inside, panel: panel))
        XCTAssertFalse(PanelDismissalMonitor.belongsToPanel(try press(other, point), panel: panel))
        XCTAssertTrue(PanelDismissalMonitor.belongsToPanel(try press(nil, panel.convertPoint(toScreen: point)), panel: panel))
        XCTAssertFalse(PanelDismissalMonitor.belongsToPanel(try press(nil, .zero), panel: panel))
        XCTAssertTrue(PanelDismissalMonitor.isIntentional(inside, since: 119))
        XCTAssertFalse(PanelDismissalMonitor.isIntentional(inside, since: 121))
    }

    func testStatusMenuStartsBelowTheBarIncludingAutoHideAndSecondaryScreens() {
        let frame = CGRect(x: -390, y: 1428, width: 24, height: 24)
        let bar = frame.insetBy(dx: -8, dy: -2)
        let anchor = AppDelegate.statusMenuAnchor(button: frame, bar: bar, visibleTop: 1420)
        XCTAssertEqual(anchor.x, frame.minX)
        let menuTopPadding: CGFloat = 5
        XCTAssertLessThan(anchor.y + menuTopPadding, 1420)
        for top: CGFloat? in [1452, nil] {
            let autoHidden = AppDelegate.statusMenuAnchor(button: frame, bar: bar, visibleTop: top)
            XCTAssertLessThan(autoHidden.y + menuTopPadding, bar.minY)
        }
    }

    func testMenuBarPressIsHandledOnceEvenWhenFocusChangedFirst() throws {
        let window = NSPanel(contentRect: CGRect(x: 350, y: 650, width: 72, height: 30),
                             styleMask: [.borderless], backing: .buffered, defer: false)
        let button = NSButton(frame: CGRect(x: 8, y: 0, width: 24, height: 24))
        window.contentView?.addSubview(button)
        func press(_ window: NSWindow?, _ point: CGPoint, _ time: TimeInterval) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [],
                                            timestamp: time, windowNumber: window?.windowNumber ?? 0,
                                            context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
        }
        let pt = CGPoint(x: 20, y: 12)
        let local = try press(window, pt, 10)
        let forwarded = try press(nil, window.convertPoint(toScreen: pt), 10)
        XCTAssertTrue(PanelDismissalMonitor.hitsStatusButton(local, button: button))
        XCTAssertTrue(PanelDismissalMonitor.hitsStatusButton(forwarded, button: button))
        XCTAssertFalse(PanelDismissalMonitor.hitsStatusButton(try press(window, .zero, 10), button: button))
        XCTAssertTrue(PanelDismissalMonitor.shouldToggle(for: local, lastDismissal: 9))
        XCTAssertFalse(PanelDismissalMonitor.shouldToggle(for: forwarded, lastDismissal: 10.005))
        XCTAssertTrue(PanelDismissalMonitor.shouldToggle(for: try press(window, pt, 10.02), lastDismissal: 10.005))
    }

    func testScrollMomentumAndEmptyScrollDoNotDismiss() throws {
        func scroll(delta: Int32, momentum: Int64 = 0) throws -> NSEvent {
            let cg = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1,
                                           wheel1: delta, wheel2: 0, wheel3: 0))
            cg.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
            return try XCTUnwrap(NSEvent(cgEvent: cg))
        }
        XCTAssertTrue(PanelDismissalMonitor.isIntentional(try scroll(delta: 20), since: 0))
        XCTAssertFalse(PanelDismissalMonitor.isIntentional(try scroll(delta: 0), since: 0))
        XCTAssertFalse(PanelDismissalMonitor.isIntentional(try scroll(delta: 20, momentum: 2), since: 0))
    }

    func testZoomPreservesCenterWithAppKitLayerAnchors() {
        let layer = CALayer()
        layer.bounds = CGRect(x: 0, y: 0, width: 1440, height: 775)
        for anchor in [CGPoint.zero, CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0, y: 1)] {
            layer.anchorPoint = anchor
            let center = CGPoint(x: (0.5 - anchor.x) * layer.bounds.width,
                                 y: (0.5 - anchor.y) * layer.bounds.height)
            for scale in [1, 1.04, LaunchpadAnimation.hiddenScale] {
                let transform = OrbitPadPanel.centeredTransform(scale: scale, layer: layer)
                let transformed = center.applying(CATransform3DGetAffineTransform(transform))
                XCTAssertEqual(transformed.x, center.x, accuracy: 0.001)
                XCTAssertEqual(transformed.y, center.y, accuracy: 0.001)
            }
        }
        XCTAssertEqual(LaunchpadAnimation.presentationDuration(showing: true, reduceMotion: true),
                       LaunchpadAnimation.reducedMotionDuration)
    }
}
