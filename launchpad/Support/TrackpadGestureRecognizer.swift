import Foundation

struct PinchMotion: Equatable, Sendable {
    let direction: TrackpadGestureAction
    let progress: Double
    let finished: Bool

    var commits: Bool { progress >= 0.60 }
    var visibility: Double { direction == .show ? progress : 1 - progress }
}

/// Raw callbacks can arrive on different threads and from more than one
/// device. Only value types cross the boundary to the main actor.
struct TrackpadFrameRouter: Sendable {
    private(set) var receivedTouch = false
    private(set) var generation: UInt = 0
    private var preset: TrackpadGesturePreset = .disabled
    private var recognizers: [UInt: TrackpadGestureRecognizer] = [:]
    private var contacts = [TrackpadTouchSample]()

    private var activeDevice: UInt?
    private var pendingMotion: PinchMotion?
    private var deliveryScheduled = false
    private var reportedContact = false

    // Multiple driver frames may arrive while SwiftUI is laying out the
    // launcher. Deliver only the latest position, including the final release.
    mutating func scheduleDelivery() -> UInt? {
        guard !deliveryScheduled, pendingMotion != nil || (receivedTouch && !reportedContact) else { return nil }
        deliveryScheduled = true
        return generation
    }

    mutating func takeDelivery(generation: UInt) -> (contact: Bool, motion: PinchMotion?)? {
        guard self.generation == generation, deliveryScheduled else { return nil }
        defer {
            pendingMotion = nil
            deliveryScheduled = false
            reportedContact = receivedTouch
        }
        return (receivedTouch && !reportedContact, pendingMotion)
    }

    mutating func configure(_ preset: TrackpadGesturePreset, devices: Set<UInt>) {
        generation &+= 1
        receivedTouch = false
        reportedContact = false
        activeDevice = nil
        pendingMotion = nil
        deliveryScheduled = false
        contacts.removeAll(keepingCapacity: true)
        self.preset = preset
        recognizers.removeAll(keepingCapacity: true)
        for device in devices { recognizers[device] = TrackpadGestureRecognizer() }
    }

    // The driver owns its frame only during the callback. Reuse the router's
    // bounded scratch buffer while the service holds its per-frame lock.
    mutating func consume(device: UInt, timestamp: Double, count: Int,
                          sampleAt: (Int) -> TrackpadTouchSample?)
        -> (generation: UInt, action: TrackpadGestureAction)? {
        guard preset != .disabled, recognizers[device] != nil else { return nil }
        contacts.removeAll(keepingCapacity: true)
        for index in 0..<count {
            if let sample = sampleAt(index) { contacts.append(sample) }
        }
        return consume(device: device, samples: contacts, timestamp: timestamp)
    }

    mutating func consume(device: UInt, samples: [TrackpadTouchSample], timestamp: Double)
        -> (generation: UInt, action: TrackpadGestureAction)? {
        guard preset != .disabled, recognizers[device] != nil else { return nil }
        if !samples.isEmpty { receivedTouch = true }
        let action = recognizers[device]?.consume(samples: samples, timestamp: timestamp, preset: preset)
        if let motion = recognizers[device]?.motion, activeDevice == nil || activeDevice == device {
            if pendingMotion?.finished != true {
                pendingMotion = motion
                activeDevice = motion.finished ? nil : device
            }
        }
        return action.map { (generation, $0) }
    }
}

struct TrackpadGestureRecognizer {
    private enum Configuration {
        static let deadZone: Float = 0.055
        static let fullDistance: Float = 0.26
        static let triggerCooldown: TimeInterval = 0.42
    }

    private(set) var motion: PinchMotion?
    private var tracking: PinchMotion?
    private var initialPinchRadius: Float?
    private var didTrigger = false
    private var lastTriggerAt = -Double.greatestFiniteMagnitude

    mutating func consume(
        samples: [TrackpadTouchSample],
        timestamp: Double,
        preset: TrackpadGesturePreset
    ) -> TrackpadGestureAction? {
        motion = nil
        guard preset != .disabled else {
            reset()
            return nil
        }
        if samples.isEmpty || samples.count != preset.fingerCount {
            if let tracking {
                motion = PinchMotion(direction: tracking.direction, progress: tracking.progress, finished: true)
                self.tracking = nil
                // A partial lift ends this gesture. Do not start a second one
                // when the same finger touches the surface again.
                didTrigger = true
            }
            initialPinchRadius = nil
            if samples.isEmpty { resetSequence() }
            return nil
        }
        guard (!didTrigger || tracking != nil), timestamp.isFinite,
              samples.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return nil }
        let radius = meanRadius(of: samples, around: centroid(of: samples))
        guard radius > 0.001 else { return nil }
        guard let initialPinchRadius else {
            self.initialPinchRadius = radius
            return nil
        }
        guard tracking != nil || timestamp - lastTriggerAt >= Configuration.triggerCooldown else { return nil }
        let delta = radius / initialPinchRadius - 1
        guard tracking != nil || abs(delta) > Configuration.deadZone else { return nil }
        let direction = tracking?.direction ?? (delta < 0 ? .show : .hide)
        let distance = direction == .show ? -delta : delta
        let fraction = (distance - Configuration.deadZone) / (Configuration.fullDistance - Configuration.deadZone)
        let next = PinchMotion(direction: direction, progress: Double(min(1, max(0, fraction))), finished: false)
        let change = abs(next.progress - (tracking?.progress ?? -1))
        let reachedEnd = next.progress == 0 || next.progress == 1
        if change >= 0.002 || (change > 0 && reachedEnd) {
            motion = next
            tracking = next
        }
        guard !didTrigger, next.progress >= 1 else { return nil }
        didTrigger = true
        lastTriggerAt = timestamp
        return direction
    }

    mutating func reset() {
        resetSequence()
        lastTriggerAt = -Double.greatestFiniteMagnitude
    }

    private mutating func resetSequence() {
        initialPinchRadius = nil
        tracking = nil
        didTrigger = false
    }

    private func centroid(of samples: [TrackpadTouchSample]) -> SIMD2<Float> {
        let total = samples.reduce(SIMD2<Float>(repeating: 0)) { partial, sample in
            partial + SIMD2(sample.x, sample.y)
        }
        return total / Float(max(samples.count, 1))
    }

    private func meanRadius(
        of samples: [TrackpadTouchSample],
        around centroid: SIMD2<Float>
    ) -> Float {
        let total = samples.reduce(Float.zero) { partial, sample in
            partial + simdDistance(SIMD2(sample.x, sample.y), centroid)
        }
        return total / Float(max(samples.count, 1))
    }

    private func simdDistance(_ lhs: SIMD2<Float>, _ rhs: SIMD2<Float>) -> Float {
        let delta = lhs - rhs
        return sqrt(delta.x * delta.x + delta.y * delta.y)
    }
}

struct TrackpadTouchSample: Sendable {
    let id: Int32
    let x: Float
    let y: Float
}
