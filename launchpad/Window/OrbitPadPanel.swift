import AppKit
import SwiftUI

/// A single borderless window. Everything outside its frame belongs to macOS.
final class OrbitPadPanel: NSPanel {
    // Scale only this compositing layer. The glass, hit targets and AppKit
    // text fields keep their final layout for the entire transition.
    private let stage = NSView(frame: .zero)
    private static let cornerRadius = LauncherLayout.panelCornerRadius
    private(set) var isClosing = false
    private(set) var hadTextFocusOnMouseDown = false
    private var animationToken = 0

    init(content: NSView, backdrop: LauncherAppearance? = nil) {
        // Set this at creation so AppKit installs nonactivating keyboard focus.
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isRestorable = false
        becomesKeyOnlyIfNeeded = false
        isOpaque = false
        backgroundColor = .clear
        acceptsMouseMovedEvents = true
        // A native shadow follows the rounded alpha mask without increasing the hit area.
        hasShadow = true
        alphaValue = 0
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isMovable = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .none

        // Keep the selected material stationary while the icon grid animates.
        let shell = NSView(frame: .zero)
        shell.wantsLayer = true
        shell.layer?.cornerRadius = Self.cornerRadius
        shell.layer?.cornerCurve = .continuous
        shell.layer?.masksToBounds = true
        let background = NSHostingView(rootView: LauncherBackdrop(
            appearance: backdrop ?? LauncherAppearance(), radius: Self.cornerRadius
        ))
        background.sizingOptions = []
        background.frame = shell.bounds
        background.autoresizingMask = [.width, .height]
        shell.addSubview(background)

        content.autoresizingMask = [.width, .height]
        stage.autoresizingMask = [.width, .height]
        stage.wantsLayer = true
        stage.addSubview(content)
        shell.addSubview(stage)
        contentView = shell
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Only the home search field is editable when a folder isn't presented.
    /// Look it up on the first printable key, never during SwiftUI layout.
    func focusSearchForTyping() {
        func findField(in view: NSView) -> NSTextField? {
            guard !view.isHidden else { return nil }
            if let field = view as? NSTextField, field.isEnabled, field.isEditable { return field }
            for child in view.subviews {
                if let field = findField(in: child) { return field }
            }
            return nil
        }
        guard let contentView, let field = findField(in: contentView),
              makeFirstResponder(field), let editor = field.currentEditor() else { return }
        editor.selectedRange = NSRange(location: editor.string.utf16.count, length: 0)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown {
            // AppKit can end editing before SwiftUI recognizes the tap on mouse-up.
            hadTextFocusOnMouseDown = firstResponder is NSTextView || firstResponder is NSTextField
        }
        super.sendEvent(event)
    }

    func containsContentPoint(_ point: NSPoint) -> Bool {
        guard let contentView, contentView.bounds.contains(point) else { return false }
        let radius = Self.cornerRadius
        let bounds = contentView.bounds
        if bounds.insetBy(dx: radius, dy: 0).contains(point) ||
            bounds.insetBy(dx: 0, dy: radius).contains(point) { return true }
        return CGPath(roundedRect: contentView.bounds, cornerWidth: radius, cornerHeight: radius,
                      transform: nil).contains(point)
    }

    func resize(to frame: CGRect) {
        guard self.frame != frame else { return }
        setFrame(frame, display: false)
        invalidateShadow()
    }

    func present(completion: (() -> Void)? = nil) {
        let reversing = isClosing
        isClosing = false
        hadTextFocusOnMouseDown = false
        ignoresMouseEvents = false
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        makeKeyAndOrderFront(nil)
        makeFirstResponder(nil)
        animate(showing: true, reversing: reversing, completion: completion)
    }

    func dismiss(completion: @escaping () -> Void) {
        isClosing = true
        ignoresMouseEvents = true
        animate(showing: false) { [weak self] in
            self?.orderOut(nil)
            self?.stage.layer?.removeAnimation(forKey: "launcherZoom")
            self?.isClosing = false
            completion()
        }
    }

    private func animate(showing: Bool, reversing: Bool = false, completion: (() -> Void)? = nil) {
        animationToken += 1
        let token = animationToken
        let reduced = LaunchpadAnimation.reduceMotion
        let duration = LaunchpadAnimation.presentationDuration(showing: showing, reduceMotion: reduced)
        let animation = LaunchpadAnimation.presentationAnimation(duration: duration, reduceMotion: reduced)
        if !reduced, let layer = stage.layer {
            let start = showing && !reversing ? LaunchpadAnimation.hiddenScale :
                (layer.presentation()?.transform.m11 ?? (showing ? LaunchpadAnimation.hiddenScale : 1))
            let finish: CGFloat = showing ? 1 : LaunchpadAnimation.hiddenScale
            let zoom = CABasicAnimation(keyPath: "transform")
            zoom.fromValue = Self.centeredTransform(scale: start, layer: layer)
            zoom.toValue = Self.centeredTransform(scale: finish, layer: layer)
            zoom.duration = duration
            zoom.timingFunction = LaunchpadAnimation.presentationTiming
            zoom.isRemovedOnCompletion = showing
            zoom.fillMode = .both
            layer.add(zoom, forKey: "launcherZoom")
        } else {
            stage.layer?.removeAnimation(forKey: "launcherZoom")
        }

        // Window opacity includes the glass rim and the system shadow. A
        // superseded hide must never order out a newly presented launcher.
        NSAnimationContext.animate(animation) {
            self.animator().alphaValue = showing ? 1 : 0
        } completion: { [weak self] in
            guard self?.animationToken == token else { return }
            completion?()
        }
    }

    static func centeredTransform(scale: CGFloat, layer: CALayer) -> CATransform3D {
        // AppKit owns the anchor point and may use a flipped layer.
        let dx = (0.5 - layer.anchorPoint.x) * layer.bounds.width
        let dy = (0.5 - layer.anchorPoint.y) * layer.bounds.height
        return CATransform3DMakeAffineTransform(CGAffineTransform(
            a: scale, b: 0, c: 0, d: scale, tx: dx * (1 - scale), ty: dy * (1 - scale)
        ))
    }
}
