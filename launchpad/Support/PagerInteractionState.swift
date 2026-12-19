import SwiftUI

/// Publishes only what the view hierarchy needs. A frame changes displacement,
/// while a page boundary changes the set of previews. Motion stays private.
@MainActor @Observable
final class PagerInteractionState {
    private(set) var target: Int?
    private(set) var center: Int?
    private(set) var displacement: CGFloat = 0
    private(set) var isPaging = false
    @ObservationIgnored private var motion = PagingMotion()

    // Decide once, at mouse-down movement. Crossing an icon later must not
    // turn an existing scroll or item drag into a page swipe.
    enum PointerRoute { case undecided, paging, nonPaging }
    @ObservationIgnored var pointerRoute: PointerRoute = .undecided

    func reset(to page: Int) {
        isPaging = false
        motion = PagingMotion(page: page)
        displacement = 0
        center = nil
        pointerRoute = .undecided
        target = nil
    }

    func invalidatePreviews() { center = nil }

    /// Returns a new center only when another page needs preloading.
    func track(distance: CGFloat, width: CGFloat, source: Int, count: Int) -> Int? {
        if !isPaging { motion = PagingMotion(page: source) }
        isPaging = true
        target = nil
        motion.track(distance: distance, width: width, count: count)
        return updatePosition(source: source, count: count)
    }

    func destination(distance: CGFloat, velocity: CGFloat, width: CGFloat, count: Int) -> Int? {
        guard motion.isTracking else { return nil }
        return motion.destination(distance: distance, speed: velocity, width: width, count: count)
    }

    /// A reduced-motion or subpixel move commits immediately.
    func settle(to page: Int, source: Int, width: CGFloat, velocity: CGFloat?,
                duration: TimeInterval, reduceMotion: Bool) -> Bool {
        if !isPaging { motion = PagingMotion(page: source) }
        if reduceMotion || abs(motion.position - CGFloat(page)) * width < 0.35 {
            reset(to: page)
            return false
        }
        isPaging = true
        target = page
        motion.settle(to: page, releaseVelocity: velocity, duration: duration)
        return true
    }

    enum Frame: Equatable {
        case unchanged
        case preload(Int)
        case arrived(Int)
    }

    func advance(by interval: TimeInterval, width: CGFloat, source: Int, count: Int) -> Frame {
        guard let target, target == motion.target else { return .unchanged }
        if motion.advance(by: interval, width: width) { return .arrived(target) }
        guard let center = updatePosition(source: source, count: count) else { return .unchanged }
        return .preload(center)
    }

    private func updatePosition(source: Int, count: Int) -> Int? {
        displacement = motion.position - CGFloat(source)
        let next = min(max(0, count - 1), max(0, Int(motion.position.rounded())))
        guard next != (center ?? source) else { return nil }
        center = next
        return next
    }
}
