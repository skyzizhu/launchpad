import SwiftUI

/// Positions and velocities are measured in pages, independent of the display
/// size. The current page is committed only after the spring comes to rest.
struct PagingMotion {
    // As a flick crosses a page boundary, only the preview that just left
    // the screen changes content. The other two keep their view identities.
    struct Preview: Identifiable {
        let index: Int
        var id: Int { index % 3 }
    }

    static func previews(around center: Int, source: Int, count: Int) -> [Preview] {
        guard count > 1 else { return [] }
        let middle = min(count - 1, max(0, center))
        return (max(0, middle - 1)...min(count - 1, middle + 1)).compactMap {
            $0 == source ? nil : Preview(index: $0)
        }
    }

    static let snapDuration: TimeInterval = 0.28
    private(set) var position: CGFloat
    private(set) var velocity: CGFloat = 0
    private(set) var target: Int?
    private(set) var isTracking = false
    private var origin: CGFloat = 0
    private var anchor = 0
    private var peak: CGFloat = 0
    private var previousTranslation: CGFloat = 0
    private var spring = Spring(duration: Self.snapDuration)

    init(page: Int = 0) { position = CGFloat(page) }

    mutating func track(distance: CGFloat, width: CGFloat, count: Int) {
        guard width > 1, count > 0 else { return }
        if !isTracking {
            origin = position
            anchor = target ?? Int(position.rounded())
            target = nil
            velocity = 0
            peak = 0
            previousTranslation = 0
            isTracking = true
        }
        let translation = -distance / width
        if abs(translation) > abs(peak) || translation * peak < 0 { peak = translation }
        let delta = translation - previousTranslation
        previousTranslation = translation
        let last = CGFloat(count - 1)
        // Apply resistance only to motion going out of bounds. On reversal
        // even the first pixel must move the visible page back under the finger.
        let next = position + delta
        let bound = min(last, max(0, next))
        let excess = next - bound
        if excess * delta > 0 {
            let prior = abs(position - min(last, max(0, position)))
            let resistance = 0.32 / pow(1 + prior / 0.06, 2)
            position = bound + (excess < 0 ? -1 : 1) * min(0.105, prior + (abs(excess) - prior) * resistance)
        } else {
            position = next
        }
    }

    func destination(distance: CGFloat, speed: CGFloat, width: CGFloat, count: Int) -> Int {
        let last = max(0, count - 1)
        func clamped(_ index: Int) -> Int { min(last, max(0, index)) }
        guard width > 1, isTracking else { return clamped(Int(position.rounded())) }
        if distance == 0 && speed == 0 { return clamped(anchor) }
        let translation = -distance / width
        let retreat = peak - translation
        let reversed = peak * retreat > 0 && abs(retreat) > 0.035
        let step = PagingInput.step(distance: distance, velocity: speed, width: width)
        let nearest = Int(position.rounded())
        if reversed {
            // After a turn, project from the visible position. The distance
            // travelled before the turn no longer determines the destination.
            let projection = min(0.45, max(-0.45, -speed / width * 0.18))
            return clamped(Int((position + projection).rounded()))
        }
        guard step != 0 else {
            return clamped(abs(translation) < 0.02 ? anchor : nearest)
        }
        // A fresh flick can advance a settling destination again. A reverse
        // flick picks the preceding visible page rather than jumping over it.
        if CGFloat(step) * (CGFloat(anchor) - origin) < 0 {
            let adjacent = step > 0 ? Int(ceil(origin)) : Int(floor(origin))
            return clamped(step > 0 ? max(adjacent, nearest) : min(adjacent, nearest))
        }
        return clamped(step > 0 ? max(anchor + 1, nearest) : min(anchor - 1, nearest))
    }

    mutating func settle(to page: Int, releaseVelocity: CGFloat? = nil, duration: TimeInterval = Self.snapDuration) {
        isTracking = false
        target = page
        spring = Spring(duration: duration, bounce: 0)
        let remaining = CGFloat(page) - position
        let proposed = releaseVelocity ?? velocity
        // Do not let a very fast release overshoot a nearby target.
        let limit = abs(remaining) * 16
        velocity = remaining * proposed > 0 ? min(limit, max(-limit, proposed)) : 0
    }

    mutating func advance(by interval: TimeInterval, width: CGFloat) -> Bool {
        guard let target else { return false }
        let end = CGFloat(target)
        spring.update(value: &position, velocity: &velocity, target: end, deltaTime: max(0, interval))
        guard abs(position - end) * width < 0.6 && abs(velocity) * width < 16 else { return false }
        position = end
        velocity = 0
        self.target = nil
        return true
    }
}
