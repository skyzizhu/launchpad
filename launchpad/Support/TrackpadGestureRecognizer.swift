import Foundation

/// Raw callbacks can arrive on different threads and from more than one
/// device. Only value types cross the boundary to the main actor.
struct TrackpadFrameRouter: Sendable {
    private(set) var receivedTouch = false
    private(set) var generation: UInt = 0
    private var preset: TrackpadGesturePreset = .disabled
    private var recognizers: [UInt: TrackpadGestureRecognizer] = [:]

    mutating func configure(_ preset: TrackpadGesturePreset, devices: Set<UInt>) {
        generation &+= 1
        receivedTouch = false
        self.preset = preset
        recognizers.removeAll(keepingCapacity: true)
        for device in devices { recognizers[device] = TrackpadGestureRecognizer() }
    }

    mutating func consume(device: UInt, samples: [TrackpadTouchSample], timestamp: Double)
        -> (generation: UInt, action: TrackpadGestureAction)? {
        guard preset != .disabled, recognizers[device] != nil else { return nil }
        if !samples.isEmpty { receivedTouch = true }
        guard let action = recognizers[device]?.consume(samples: samples, timestamp: timestamp, preset: preset)
        else { return nil }
        return (generation, action)
    }
}

struct TrackpadGestureRecognizer {
    private enum Configuration {
        static let pinchInScale: Float = 0.74
        static let pinchOutScale: Float = 1.26
        static let triggerCooldown: TimeInterval = 0.42
    }

    private var initialPinchRadius: Float?
    private var didTrigger = false
    private var lastTriggerAt = -Double.greatestFiniteMagnitude

    mutating func consume(
        samples: [TrackpadTouchSample],
        timestamp: Double,
        preset: TrackpadGesturePreset
    ) -> TrackpadGestureAction? {
        guard preset != .disabled else {
            reset()
            return nil
        }

        if samples.isEmpty {
            resetSequence()
            return nil
        }
        guard !didTrigger else { return nil }
        guard timestamp.isFinite, samples.count == requiredTouchCount(for: preset),
              samples.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else {
            initialPinchRadius = nil
            return nil
        }
        let radius = meanRadius(of: samples, around: centroid(of: samples))
        guard radius > 0.001 else { return nil }
        if initialPinchRadius == nil {
            initialPinchRadius = radius
            return nil
        }
        guard let initialPinchRadius,
              timestamp - lastTriggerAt >= Configuration.triggerCooldown else { return nil }

        let scale = radius / initialPinchRadius
        let action: TrackpadGestureAction?
        if scale <= Configuration.pinchInScale {
            action = .show
        } else if scale >= Configuration.pinchOutScale {
            action = .hide
        } else {
            action = nil
        }

        if action != nil {
            didTrigger = true
            lastTriggerAt = timestamp
        }
        return action
    }

    mutating func reset() {
        resetSequence()
        lastTriggerAt = -Double.greatestFiniteMagnitude
    }

    private func requiredTouchCount(for preset: TrackpadGesturePreset) -> Int? {
        switch preset {
        case .disabled: return nil
        case .fourFingerPinch: return 4
        case .fiveFingerPinch: return 5
        }
    }

    private mutating func resetSequence() {
        initialPinchRadius = nil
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
