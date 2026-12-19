import Foundation

/// One physical gesture may produce hundreds of deltas and a separate inertia
/// stream. Only direct movement contributes to the destination.
struct PagingInput {
    enum Action: Equatable {
        case step(Int)
        case offset(CGFloat)
        case release(distance: CGFloat, velocity: CGFloat)
    }

    private enum Axis { case undecided, horizontal, vertical }
    private var axis = Axis.undecided
    private var distance: CGFloat = 0
    private var vertical: CGFloat = 0
    private var velocity: CGFloat = 0
    private var lastSample: TimeInterval?
    private var lastStep: (direction: Int, time: TimeInterval)?
    var isTracking: Bool { lastSample != nil }

    mutating func wheel(x: CGFloat, y: CGFloat, time: TimeInterval) -> Action? {
        let delta = abs(x) > abs(y) ? x : y
        guard delta != 0 else { return nil }
        let direction = delta < 0 ? 1 : -1
        if let lastStep, lastStep.direction == direction, time - lastStep.time < 0.26 { return nil }
        lastStep = (direction, time)
        return .step(direction)
    }

    mutating func move(x: CGFloat, y: CGFloat, time: TimeInterval) -> Action? {
        guard x != 0 || y != 0 else { return nil }
        let interval = time - (lastSample ?? time - 1 / 60)
        lastSample = time
        distance += x
        vertical += y
        if axis == .undecided, max(abs(distance), abs(vertical)) >= 5 {
            axis = abs(distance) > abs(vertical) ? .horizontal : .vertical
        }
        guard axis == .horizontal else { return nil }

        // Recent, time-normalized velocity avoids treating a fast start followed
        // by a hold or reversal as a flick. Limit noise from batched events.
        let dt = min(0.10, max(1 / 240, interval))
        let sample = x / dt
        if interval > 0.10 || sample * velocity < 0 { velocity = 0 }
        velocity += (sample - velocity) * (1 - exp(-dt / 0.035))
        return .offset(distance)
    }

    mutating func finish(at time: TimeInterval, cancelled: Bool = false) -> Action? {
        defer {
            axis = .undecided
            distance = 0
            vertical = 0
            velocity = 0
            lastSample = nil
        }
        guard axis == .horizontal, let lastSample else { return nil }
        guard !cancelled else { return .release(distance: 0, velocity: 0) }
        return .release(distance: distance, velocity: time - lastSample <= 0.09 ? velocity : 0)
    }

    static func step(distance: CGFloat, velocity: CGFloat, width: CGFloat) -> Int {
        guard width > 1 else { return 0 }
        let projected = distance + velocity * 0.16
        let flick = abs(distance) >= min(24, width * 0.035)
            && distance * velocity > 0 && abs(projected) >= width * 0.13
        guard abs(distance) >= width * 0.21 || flick else { return 0 }
        return distance < 0 ? 1 : -1
    }
}
