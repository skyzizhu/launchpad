//
//  OrbitPadPanel.swift
//  OrbitPad
//
//  The full-screen borderless panel that hosts the SwiftUI layer. Owns the
//  blurred screenshot background and the show/hide animation.
//

import AppKit
import SwiftUI

final class OrbitPadPanel: NSPanel {
    private let backgroundView: BlurredBackgroundView
    private(set) var isOpenAnimating = false
    private(set) var isClosing = false
    private var animationToken: Int = 0
    static let launchpadShowDuration: TimeInterval = LaunchpadAnimation.openDuration
    static let launchpadHideDuration: TimeInterval = LaunchpadAnimation.closeDuration

    init() {
        self.backgroundView = BlurredBackgroundView()
        let frame = NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        super.init(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        isOpaque = false
        backgroundColor = .clear
        ignoresMouseEvents = false
        acceptsMouseMovedEvents = true
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isMovableByWindowBackground = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .none
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        becomesKeyOnlyIfNeeded = false

        backgroundView.autoresizingMask = [.width, .height]

        // The background view fills the panel; SwiftUI sits on top of it.
        contentView = backgroundView
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    /// Show the panel on `screen` with the classic Launchpad reveal animation.
    func present(
        on screen: NSScreen,
        content: NSView,
        alongsideAnimation: (() -> Void)? = nil,
        stabilizeBeforeAnimating: Bool = false
    ) {
        animationToken += 1
        let token = animationToken
        isOpenAnimating = true
        isClosing = false
        backgroundView.removeVisualAnimations()
        content.layer?.removeAllAnimations()
        contentView?.layer?.removeAllAnimations()

        let full = screen.frame

        level = .floating
        setFrame(full, display: true)
        backgroundView.fillFullscreen(size: full.size)
        backgroundView.needsLayout = true
        backgroundView.layoutSubtreeIfNeeded()
        backgroundView.captureBackground(screen: screen, visibleFrameInScreen: full)
        backgroundView.setBottomFadeHeight(0)
        backgroundView.setDockCutout(.zero)
        backgroundView.setVeilAlpha(LaunchpadBackdrop.baseVeilAlpha)

        backgroundView.fillFullscreen(size: full.size)
        backgroundView.hostSwiftUI(content)
        backgroundView.resetSwiftContentLayout()
        content.layoutSubtreeIfNeeded()
        backgroundView.layoutSubtreeIfNeeded()

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        alphaValue = 1
        backgroundView.backdropAlpha = 0
        backgroundView.contentAlpha = 0
        backgroundView.contentScale = reduceMotion
            ? LaunchpadAnimation.windowContentPresentedScale
            : LaunchpadAnimation.windowContentHiddenScale
        backgroundView.setContentRasterized(!reduceMotion)
        makeKeyAndOrderFront(nil)
        makeFirstResponder(backgroundView)
        backgroundView.resetSwiftContentLayout()
        content.layoutSubtreeIfNeeded()
        backgroundView.layoutSubtreeIfNeeded()

        let startAnimation = { [weak self] in
            guard let self, self.animationToken == token else { return }
            self.backgroundView.resetSwiftContentLayout()
            content.layoutSubtreeIfNeeded()
            self.backgroundView.layoutSubtreeIfNeeded()

            self.animateMenuBarCover(showing: true, reduceMotion: reduceMotion, alongsideAnimation: alongsideAnimation)
            self.backgroundView.animateLaunchpadPresentation(
                showing: true,
                duration: reduceMotion ? LaunchpadAnimation.reducedMotionDuration : Self.launchpadShowDuration,
                timingFunction: LaunchpadAnimation.coreTimingFunction,
                reduceMotion: reduceMotion
            ) { [weak self] in
                guard let self, self.animationToken == token else { return }
                self.backgroundView.setContentRasterized(false)
                self.isOpenAnimating = false
                self.isClosing = false
            }
        }

        if stabilizeBeforeAnimating {
            stabilizeHostedContent(content, token: token) { [weak self] in
                guard let self, self.animationToken == token else { return }
                startAnimation()
            }
        } else {
            startAnimation()
        }
    }

    private func stabilizeHostedContent(
        _ content: NSView,
        token: Int,
        completion: @escaping () -> Void
    ) {
        backgroundView.resetSwiftContentLayout()
        content.layoutSubtreeIfNeeded()
        backgroundView.layoutSubtreeIfNeeded()

        DispatchQueue.main.async { [weak self, weak content] in
            guard let self, let content, self.animationToken == token else { return }
            self.backgroundView.resetSwiftContentLayout()
            content.layoutSubtreeIfNeeded()
            self.backgroundView.layoutSubtreeIfNeeded()

            DispatchQueue.main.async { [weak self, weak content] in
                guard let self, let content, self.animationToken == token else { return }
                self.backgroundView.resetSwiftContentLayout()
                content.layoutSubtreeIfNeeded()
                self.backgroundView.layoutSubtreeIfNeeded()
                completion()
            }
        }
    }

    /// Hide with reverse animation; calls completion after the fade.
    func dismiss(
        alongsideAnimation: (() -> Void)? = nil,
        completion: (() -> Void)? = nil
    ) {
        animationToken += 1
        let token = animationToken
        isOpenAnimating = true
        isClosing = true
        backgroundView.removeVisualAnimations()
        contentView?.layer?.removeAllAnimations()
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        backgroundView.setContentRasterized(!reduceMotion)
        animateMenuBarCover(showing: false, reduceMotion: reduceMotion, alongsideAnimation: alongsideAnimation)
        backgroundView.animateLaunchpadPresentation(
            showing: false,
            duration: reduceMotion ? LaunchpadAnimation.reducedMotionDuration : Self.launchpadHideDuration,
            timingFunction: LaunchpadAnimation.coreTimingFunction,
            reduceMotion: reduceMotion
        ) { [weak self] in
            guard let self, self.animationToken == token else { return }
            self.backgroundView.setContentRasterized(false)
            self.isOpenAnimating = false
            self.isClosing = false
            self.alphaValue = 0
            self.backgroundView.backdropAlpha = 0
            self.setFrame(self.screen?.frame ?? self.frame, display: false)
            self.orderOut(nil)
            completion?()
        }
    }

    /// Reposition and recapture the background on screen change.
    func move(to screen: NSScreen, content: NSView) {
        present(on: screen, content: content)
    }

    private func animateMenuBarCover(
        showing: Bool,
        reduceMotion: Bool,
        alongsideAnimation: (() -> Void)?
    ) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = reduceMotion
                ? LaunchpadAnimation.reducedMotionDuration
                : (showing ? Self.launchpadShowDuration : Self.launchpadHideDuration)
            ctx.timingFunction = LaunchpadAnimation.coreTimingFunction
            alongsideAnimation?()
        }
    }
}
