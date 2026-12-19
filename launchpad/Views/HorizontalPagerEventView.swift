import AppKit
import SwiftUI

struct HorizontalPagerEventView: NSViewRepresentable {
    let enabled: Bool
    let settling: Bool
    let onFrame: (TimeInterval) -> Void
    let onAction: (PagingInput.Action) -> Void

    func makeNSView(context: Context) -> EventView { EventView() }

    func updateNSView(_ view: EventView, context: Context) {
        view.onFrame = settling ? onFrame : nil
        view.onAction = enabled ? onAction : nil
        if !enabled { view.reset() }
    }

    static func dismantleNSView(_ view: EventView, coordinator: ()) {
        view.detach()
    }

    final class EventView: NSView {
        var onAction: ((PagingInput.Action) -> Void)?
        var onFrame: ((TimeInterval) -> Void)? {
            didSet {
                link?.isPaused = onFrame == nil
                if onFrame == nil { previousFrame = nil }
            }
        }
        private var link: CADisplayLink?
        private var previousFrame: TimeInterval?
        private var monitor: Any?
        private var input = PagingInput()
        private var timeout: Task<Void, Never>?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            detach()
            guard let window else { return }
            let displayLink = window.displayLink(target: self, selector: #selector(tick))
            displayLink.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
            displayLink.isPaused = onFrame == nil
            displayLink.add(to: .main, forMode: .common)
            link = displayLink
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .swipe]) { [weak self] event in
                guard let self, self.handle(event) else { return event }
                return nil
            }
        }

        @objc private func tick(_ sender: CADisplayLink) {
            let interval = sender.targetTimestamp - (previousFrame ?? sender.timestamp)
            previousFrame = sender.targetTimestamp
            onFrame?(interval)
        }

        func reset() {
            timeout?.cancel()
            timeout = nil
            input = PagingInput()
        }

        func detach() {
            link?.invalidate()
            link = nil
            previousFrame = nil
            reset()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        private func handle(_ event: NSEvent) -> Bool {
            guard let onAction, let window, window.isVisible else { return false }
            let point: CGPoint
            if event.window === window {
                point = event.locationInWindow
            } else if event.window == nil, window.isKeyWindow {
                // Windowless scroll events use screen coordinates.
                point = window.convertPoint(fromScreen: event.locationInWindow)
                guard window.contentView?.bounds.contains(point) == true else { return false }
            } else {
                return false
            }
            guard input.isTracking || bounds.contains(convert(point, from: nil)) else { return false }

            let time = event.timestamp
            if event.type == .swipe {
                guard abs(event.deltaX) > abs(event.deltaY) else { return false }
                if let action = input.finish(at: time) ?? input.wheel(x: event.deltaX, y: 0, time: time) {
                    onAction(action)
                }
                return true
            }
            let phase = event.phase
            // An old inertia tail can arrive after the next touch has started.
            // It must never release or advance the new gesture.
            if !event.momentumPhase.isEmpty { return true }
            if phase.contains(.cancelled) {
                finish(at: time, cancelled: true)
                return true
            }
            if phase.contains(.began) { finish(at: time) }
            let x = event.scrollingDeltaX, y = event.scrollingDeltaY
            // Some high-resolution mouse wheels send points but no touch phases.
            if !event.hasPreciseScrollingDeltas || (phase.isEmpty && !input.isTracking && abs(y) > abs(x)) {
                if let action = input.wheel(x: x, y: y, time: time) { onAction(action) }
                return true
            }
            if let action = input.move(x: x, y: y, time: time) { onAction(action) }
            if phase.contains(.ended) {
                finish(at: time)
            } else if phase.isEmpty && input.isTracking {
                // Only unphased devices need an idle timer. A trackpad user
                // can hold the page still indefinitely before reversing.
                timeout?.cancel()
                timeout = Task { @MainActor [weak self] in
                    do { try await Task.sleep(for: .milliseconds(105)) }
                    catch { return }
                    self?.finish(at: time)
                }
            }
            return true
        }

        private func finish(at time: TimeInterval, cancelled: Bool = false) {
            timeout?.cancel()
            timeout = nil
            if let action = input.finish(at: time, cancelled: cancelled) { onAction?(action) }
        }
    }
}
