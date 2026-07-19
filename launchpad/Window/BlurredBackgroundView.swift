//
//  BlurredBackgroundView.swift
//  OrbitPad
//
//  Backing NSView for the panel. The backdrop renders the user's desktop
//  wallpaper as a blurred bitmap, then applies a light veil for contrast.
//

import AppKit
import CoreImage
import SwiftUI

final class BlurredBackgroundView: NSView {

    var onMouseDown: (() -> Void)?

    /// SwiftUI content's opacity (animated 0 -> 1 on open).
    @objc dynamic var contentAlpha: CGFloat = 1 {
        didSet { applySwiftLayerState() }
    }
    /// SwiftUI content's scale (animated 1.08 -> 1 on open).
    @objc dynamic var contentScale: CGFloat = 1 {
        didSet { applySwiftLayerState() }
    }
    /// Backdrop opacity, animated separately from the SwiftUI content.
    @objc dynamic var backdropAlpha: CGFloat = 1 {
        didSet { applyBackdropLayerState() }
    }
    private let wallpaperLayer = CALayer()
    private let veilLayer = CALayer()
    private let contentContainerView = NSView()
    private var swiftLayer: CALayer?
    private var contentRasterized = false
    private var wallpaperFrame: CGRect?
    private var bottomFadeHeight: CGFloat = 0
    private var backingScale: CGFloat = NSScreen.main?.backingScaleFactor ?? 1
    /// Rect (in this view's coordinate space) occupied by the Dock; we keep it
    /// transparent so the real Dock shows through. `.zero` = no cutout.
    private var dockCutoutRect: CGRect = .zero
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private static var wallpaperCache: [String: CGImage] = [:]
    private static let bundledBackgroundName = NSImage.Name("DefaultLaunchBackground")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configureView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureView()
    }

    private func configureView() {
        autoresizingMask = [.width, .height]
        wantsLayer = true
        layer?.masksToBounds = true

        wallpaperLayer.frame = bounds
        wallpaperLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        wallpaperLayer.contentsGravity = .resizeAspectFill
        layer?.addSublayer(wallpaperLayer)

        veilLayer.frame = bounds
        veilLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        veilLayer.backgroundColor = NSColor.black.withAlphaComponent(0.14).cgColor
        layer?.addSublayer(veilLayer)

        contentContainerView.frame = bounds
        contentContainerView.autoresizingMask = [.width, .height]
        contentContainerView.wantsLayer = true
        contentContainerView.layer?.masksToBounds = false
        addSubview(contentContainerView)
        swiftLayer = contentContainerView.layer
        applyBackdropLayerState()
        applySwiftLayerState()
    }

    override var acceptsFirstResponder: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, alphaValue > 0, bounds.contains(point) else { return nil }
        if onMouseDown != nil { return self }
        for subview in subviews.reversed() {
            let converted = subview.convert(point, from: self)
            if let hit = subview.hitTest(converted) {
                return hit
            }
        }
        return self
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseMoved(with event: NSEvent) {}
    override func mouseEntered(with event: NSEvent) {}
    override func mouseExited(with event: NSEvent) {}
    override func mouseDown(with event: NSEvent) {
        onMouseDown?()
    }
    override func mouseDragged(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {}

    override func scrollWheel(with event: NSEvent) {}
    override func swipe(with event: NSEvent) {}

    override func layout() {
        super.layout()
        wallpaperLayer.frame = wallpaperFrame ?? bounds
        veilLayer.frame = bounds
        layoutContentContainer()
        updateVisibilityMask()
        applyBackdropLayerState()
        applySwiftLayerState()
    }

    /// Refreshes the blurred desktop wallpaper for the current screen.
    func captureBackground(screen: NSScreen, visibleFrameInScreen: NSRect? = nil) {
        applyBackingScale(screen.backingScaleFactor)
        let image = blurredWallpaperImage(for: screen)
        if let image, let visibleFrameInScreen {
            wallpaperLayer.contents = croppedImage(image, for: visibleFrameInScreen, on: screen)
            wallpaperFrame = nil
            wallpaperLayer.contentsGravity = .resize
        } else {
            wallpaperLayer.contents = image
            wallpaperLayer.contentsGravity = .resizeAspectFill
        }
        if visibleFrameInScreen == nil {
            wallpaperFrame = nil
        }
        wallpaperLayer.frame = wallpaperFrame ?? bounds
        veilLayer.frame = bounds
        updateVisibilityMask()
    }

    /// Shows a slice of the same full-screen blurred wallpaper used by the
    /// main panel. This avoids color/scale drift from separately cropping and
    /// stretching a tiny strip for the menu-bar cover window.
    func captureFullscreenAlignedSlice(screen: NSScreen, sliceFrameInScreen: NSRect) {
        applyBackingScale(screen.backingScaleFactor)
        guard let image = blurredWallpaperImage(for: screen) else {
            wallpaperLayer.contents = nil
            wallpaperFrame = nil
            updateVisibilityMask()
            return
        }

        wallpaperLayer.contents = croppedImage(image, for: screen.frame, on: screen)
        wallpaperLayer.contentsGravity = .resize
        wallpaperFrame = CGRect(
            x: screen.frame.minX - sliceFrameInScreen.minX,
            y: screen.frame.minY - sliceFrameInScreen.minY,
            width: screen.frame.width,
            height: screen.frame.height
        )
        wallpaperLayer.frame = wallpaperFrame ?? bounds
        veilLayer.frame = bounds
        updateVisibilityMask()
    }

    private func applyBackingScale(_ scale: CGFloat) {
        backingScale = max(1, scale)
        layer?.contentsScale = backingScale
        wallpaperLayer.contentsScale = backingScale
        veilLayer.contentsScale = backingScale
        swiftLayer?.contentsScale = backingScale
        swiftLayer?.rasterizationScale = backingScale
        contentContainerView.layer?.contentsScale = backingScale
        contentContainerView.layer?.rasterizationScale = backingScale
    }

    func setBottomFadeHeight(_ height: CGFloat) {
        bottomFadeHeight = max(0, height)
        updateVisibilityMask()
    }

    /// Set the Dock's rect in this view's coords; that area is punched out of
    /// the mask so the real Dock shows through. Pass `.zero` to remove it.
    func setDockCutout(_ rect: CGRect) {
        dockCutoutRect = rect
        updateVisibilityMask()
    }

    func setVeilAlpha(_ alpha: CGFloat) {
        veilLayer.backgroundColor = NSColor.black.withAlphaComponent(alpha).cgColor
        applyBackdropLayerState()
    }

    func animateVeilAlpha(to alpha: CGFloat, duration: TimeInterval) {
        let targetColor = NSColor.black.withAlphaComponent(alpha).cgColor
        let animation = CABasicAnimation(keyPath: "backgroundColor")
        animation.fromValue = veilLayer.presentation()?.backgroundColor ?? veilLayer.backgroundColor
        animation.toValue = targetColor
        animation.duration = duration
        animation.timingFunction = LaunchpadAnimation.coreTimingFunction

        veilLayer.backgroundColor = targetColor
        veilLayer.add(animation, forKey: "veilBackgroundColor")
    }

    func removeVisualAnimations() {
        layer?.removeAllAnimations()
        wallpaperLayer.removeAllAnimations()
        veilLayer.removeAllAnimations()
        swiftLayer?.removeAllAnimations()
    }

    func setContentRasterized(_ enabled: Bool) {
        contentRasterized = enabled
        applySwiftLayerState()
    }

    func animateLaunchpadPresentation(
        showing: Bool,
        duration: TimeInterval,
        timingFunction: CAMediaTimingFunction,
        reduceMotion: Bool,
        completion: (() -> Void)? = nil
    ) {
        guard let swiftLayer else {
            backdropAlpha = showing ? 1 : 0
            contentAlpha = showing ? 1 : 0
            contentScale = showing
                ? LaunchpadAnimation.windowContentPresentedScale
                : LaunchpadAnimation.windowContentHiddenScale
            completion?()
            return
        }

        let targetBackdropAlpha: CGFloat = showing ? 1 : 0
        let targetContentAlpha: CGFloat = showing ? 1 : 0
        let targetContentScale: CGFloat = reduceMotion
            ? LaunchpadAnimation.windowContentPresentedScale
            : (showing
                ? LaunchpadAnimation.windowContentPresentedScale
                : LaunchpadAnimation.windowContentHiddenScale)

        let currentBackdropAlpha = wallpaperLayer.presentation()?.opacity ?? wallpaperLayer.opacity
        let currentContentAlpha = swiftLayer.presentation()?.opacity ?? swiftLayer.opacity
        let currentTransform = swiftLayer.presentation()?.transform ?? swiftLayer.transform

        removeVisualAnimations()

        backdropAlpha = targetBackdropAlpha
        contentAlpha = targetContentAlpha
        contentScale = targetContentScale

        let contentTargetTransform = CATransform3DMakeScale(targetContentScale, targetContentScale, 1)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        swiftLayer.opacity = Float(targetContentAlpha)
        swiftLayer.transform = contentTargetTransform
        wallpaperLayer.opacity = Float(targetBackdropAlpha)
        veilLayer.opacity = Float(targetBackdropAlpha)
        CATransaction.commit()

        guard duration > 0 else {
            completion?()
            return
        }

        CATransaction.begin()
        CATransaction.setCompletionBlock(completion)

        let backdropAnimation = CABasicAnimation(keyPath: "opacity")
        backdropAnimation.fromValue = currentBackdropAlpha
        backdropAnimation.toValue = Float(targetBackdropAlpha)
        backdropAnimation.duration = duration
        backdropAnimation.timingFunction = timingFunction
        backdropAnimation.isRemovedOnCompletion = true

        let veilAnimation = CABasicAnimation(keyPath: "opacity")
        veilAnimation.fromValue = currentBackdropAlpha
        veilAnimation.toValue = Float(targetBackdropAlpha)
        veilAnimation.duration = duration
        veilAnimation.timingFunction = timingFunction
        veilAnimation.isRemovedOnCompletion = true

        wallpaperLayer.add(backdropAnimation, forKey: "orbitpad.backdrop.opacity")
        veilLayer.add(veilAnimation, forKey: "orbitpad.veil.opacity")

        let contentOpacityAnimation = CABasicAnimation(keyPath: "opacity")
        contentOpacityAnimation.fromValue = currentContentAlpha
        contentOpacityAnimation.toValue = Float(targetContentAlpha)
        contentOpacityAnimation.duration = duration
        contentOpacityAnimation.timingFunction = timingFunction
        contentOpacityAnimation.isRemovedOnCompletion = true
        swiftLayer.add(contentOpacityAnimation, forKey: "orbitpad.content.opacity")

        if !reduceMotion {
            let transformAnimation = CABasicAnimation(keyPath: "transform")
            transformAnimation.fromValue = currentTransform
            transformAnimation.toValue = contentTargetTransform
            transformAnimation.duration = duration
            transformAnimation.timingFunction = timingFunction
            transformAnimation.isRemovedOnCompletion = true
            swiftLayer.add(transformAnimation, forKey: "orbitpad.content.transform")
        }

        CATransaction.commit()
    }

    func fillFullscreen(size: CGSize) {
        frame = NSRect(origin: .zero, size: size)
        wallpaperLayer.frame = wallpaperFrame ?? bounds
        veilLayer.frame = bounds
        layoutContentContainer()
        updateVisibilityMask()
        applyBackdropLayerState()
        applySwiftLayerState()
    }

    /// Mount the SwiftUI content as the top subview, wrapped for animation.
    /// Idempotent: re-mounting the same view just re-applies the entry transform.
    func hostSwiftUI(_ content: NSView) {
        let targetBounds = bounds
        contentContainerView.subviews
            .filter { $0 !== content }
            .forEach { $0.removeFromSuperview() }
        content.frame = targetBounds
        content.autoresizingMask = [.width, .height]
        content.wantsLayer = true
        if contentContainerView.superview !== self {
            addSubview(contentContainerView)
        }
        if content.superview !== contentContainerView {
            contentContainerView.addSubview(content)
        }
        layoutContentContainer()
        content.needsLayout = true
        content.layoutSubtreeIfNeeded()
        swiftLayer = contentContainerView.layer
        swiftLayer?.rasterizationScale = backingScale
        applySwiftLayerState()
    }

    func resetSwiftContentLayout() {
        let targetBounds = bounds
        contentContainerView.subviews
            .forEach { subview in
                subview.frame = targetBounds
                subview.needsLayout = true
                subview.layoutSubtreeIfNeeded()
            }
        layoutContentContainer()
        needsLayout = true
        layoutSubtreeIfNeeded()
        applySwiftLayerState()
    }

    private func layoutContentContainer() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentContainerView.frame = bounds
        contentContainerView.layer?.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        contentContainerView.layer?.bounds = bounds
        contentContainerView.layer?.position = CGPoint(x: bounds.midX, y: bounds.midY)
        contentContainerView.subviews.forEach { subview in
            subview.frame = bounds
        }
        CATransaction.commit()
    }

    private func applySwiftLayerState() {
        guard let swiftLayer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        swiftLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        swiftLayer.bounds = bounds
        swiftLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        swiftLayer.opacity = Float(contentAlpha)
        swiftLayer.transform = CATransform3DMakeScale(contentScale, contentScale, 1)
        swiftLayer.shouldRasterize = contentRasterized
        swiftLayer.rasterizationScale = backingScale
        CATransaction.commit()
    }

    private func applyBackdropLayerState() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wallpaperLayer.opacity = Float(backdropAlpha)
        veilLayer.opacity = Float(backdropAlpha)
        CATransaction.commit()
    }

    private func updateVisibilityMask() {
        guard bounds.width > 0, bounds.height > 0 else {
            layer?.mask = nil
            return
        }

        // No Dock cutout and no bottom fade → fully visible.
        guard dockCutoutRect != .zero || bottomFadeHeight > 0 else {
            layer?.mask = nil
            return
        }

        // Build a single alpha mask image: opaque everywhere except the Dock
        // rectangle (and an optional bottom fade). CALayer.mask uses this image's
        // alpha to decide visibility per pixel.
        let scale = backingScale
        let pixelSize = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        guard let context = CGContext(
            data: nil,
            width: Int(pixelSize.width),
            height: Int(pixelSize.height),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
        ) else {
            layer?.mask = nil
            return
        }
        context.scaleBy(x: scale, y: scale)

        // Default: fully opaque (the whole backdrop is visible).
        context.setAlpha(1)
        context.fill(bounds)

        // Punch out the Dock area: alpha 0 there.
        if dockCutoutRect != .zero, bounds.intersects(dockCutoutRect) {
            context.setBlendMode(.clear)
            // Hard edge + tiny feather so the cutout doesn't look pasted on.
            let feather: CGFloat = 2
            context.fill(dockCutoutRect.insetBy(dx: -feather, dy: -feather))
        }

        // Optional bottom fade.
        if bottomFadeHeight > 0 {
            let fadeHeight = min(bottomFadeHeight, bounds.height)
            let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceGray(),
                colors: [CGColor(gray: 1, alpha: 1),
                         CGColor(gray: 1, alpha: 0)] as CFArray,
                locations: [0, 1]
            )!
            let start = CGPoint(x: bounds.midX, y: bounds.minY)
            let end = CGPoint(x: bounds.midX, y: bounds.minY + fadeHeight)
            context.setBlendMode(.destinationIn)
            context.drawLinearGradient(
                gradient,
                start: start,
                end: end,
                options: []
            )
        }

        guard let image = context.makeImage() else {
            layer?.mask = nil
            return
        }

        let maskLayer = CALayer()
        maskLayer.frame = bounds
        maskLayer.contents = image
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.mask = maskLayer
        CATransaction.commit()
    }

    private func blurredWallpaperImage(for screen: NSScreen) -> CGImage? {
        let dimensions = "\(Int(screen.frame.width))x\(Int(screen.frame.height))"
        let appearance = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) ?? .aqua
        let source: (image: NSImage, cacheKey: String)

        if let url = NSWorkspace.shared.desktopImageURL(for: screen),
           let desktopImage = NSImage(contentsOf: url) {
            source = (desktopImage, "desktop|\(url.path)|\(dimensions)")
        } else if let bundledImage = NSImage(named: Self.bundledBackgroundName) {
            source = (
                bundledImage,
                "bundled|\(Self.bundledBackgroundName)|\(appearance.rawValue)|\(dimensions)"
            )
        } else {
            return nil
        }

        let cacheKey = source.cacheKey
        if let cached = Self.wallpaperCache[cacheKey] {
            return cached
        }

        var proposedRect = NSRect(origin: .zero, size: source.image.size)
        var resolvedImage: CGImage?
        effectiveAppearance.performAsCurrentDrawingAppearance {
            resolvedImage = source.image.cgImage(
                forProposedRect: &proposedRect,
                context: nil,
                hints: nil
            )
        }
        guard let cgImage = resolvedImage else {
            return nil
        }

        let input = CIImage(cgImage: cgImage)
        let clamped = input.clampedToExtent()
        guard let filter = CIFilter(name: "CIGaussianBlur") else { return cgImage }
        filter.setValue(clamped, forKey: kCIInputImageKey)
        filter.setValue(34, forKey: kCIInputRadiusKey)
        guard let output = filter.outputImage?.cropped(to: input.extent),
              let blurred = ciContext.createCGImage(output, from: input.extent) else {
            return cgImage
        }
        Self.wallpaperCache[cacheKey] = blurred
        return blurred
    }

    private func croppedImage(_ image: CGImage, for rect: NSRect, on screen: NSScreen) -> CGImage {
        let screenFrame = screen.frame
        guard screenFrame.width > 0, screenFrame.height > 0 else { return image }

        let imageWidth = CGFloat(image.width)
        let imageHeight = CGFloat(image.height)
        let scale = max(screenFrame.width / imageWidth, screenFrame.height / imageHeight)
        let visibleSourceWidth = screenFrame.width / scale
        let visibleSourceHeight = screenFrame.height / scale
        let sourceOriginX = max(0, (imageWidth - visibleSourceWidth) / 2)
        let sourceOriginY = max(0, (imageHeight - visibleSourceHeight) / 2)

        let normalizedX = (rect.minX - screenFrame.minX) / screenFrame.width
        let normalizedYFromTop = (screenFrame.maxY - rect.maxY) / screenFrame.height
        let normalizedWidth = rect.width / screenFrame.width
        let normalizedHeight = rect.height / screenFrame.height

        let crop = CGRect(
            x: sourceOriginX + normalizedX * visibleSourceWidth,
            y: sourceOriginY + normalizedYFromTop * visibleSourceHeight,
            width: normalizedWidth * visibleSourceWidth,
            height: normalizedHeight * visibleSourceHeight
        ).integral.intersection(CGRect(x: 0, y: 0, width: imageWidth, height: imageHeight))

        return image.cropping(to: crop) ?? image
    }
}
