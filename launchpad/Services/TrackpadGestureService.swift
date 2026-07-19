//
//  TrackpadGestureService.swift
//  OrbitPad
//
//  Optional system-wide trackpad gestures. macOS does not expose global raw
//  contacts through public AppKit APIs, so this service dynamically loads the
//  private MultitouchSupport framework. Every symbol is optional: an OS update
//  can disable this feature without affecting the rest of OrbitPad.
//

import CoreFoundation
import Darwin
import Foundation

enum TrackpadGesturePreset: String, CaseIterable, Identifiable, Sendable {
    case disabled
    case fourFingerPinch
    case fiveFingerPinch

    var id: String { rawValue }
}

enum TrackpadGestureAction: Equatable, Sendable {
    case show
    case hide
}

enum SystemTrackpadGesturePreferences {
    private static let fourFingerAppsPinchKey = "TrackpadFourFingerPinchGesture"
    private static let fiveFingerAppsPinchKey = "TrackpadFiveFingerPinchGesture"
    private static let preferenceDomains = [
        "com.apple.AppleMultitouchTrackpad",
        "com.apple.driver.AppleBluetoothMultitouch.trackpad"
    ]

    static func isAppsPinchGestureEnabled(for preset: TrackpadGesturePreset) -> Bool {
        guard let key = preferenceKey(for: preset) else { return false }
        return isAppsPinchGestureEnabled(
            values: preferenceDomains.compactMap { preferenceValue(for: key, in: $0) }
        )
    }

    static func isAppsPinchGestureEnabled(values: [Int]) -> Bool {
        values.contains { $0 != 0 }
    }

    private static func preferenceKey(for preset: TrackpadGesturePreset) -> String? {
        switch preset {
        case .disabled: return nil
        case .fourFingerPinch: return fourFingerAppsPinchKey
        case .fiveFingerPinch: return fiveFingerAppsPinchKey
        }
    }

    private static func preferenceValue(for key: String, in domain: String) -> Int? {
        let applicationID = domain as CFString
        CFPreferencesAppSynchronize(applicationID)
        return (CFPreferencesCopyAppValue(key as CFString, applicationID) as? NSNumber)?
            .intValue
    }
}

final class TrackpadGestureService: @unchecked Sendable {
    enum Status: Equatable, Sendable {
        case disabled
        case running
        case unavailable
        case failed
    }

    static let shared = TrackpadGestureService()

    var onAction: ((TrackpadGestureAction) -> Void)?
    var onStatusChange: ((Status) -> Void)?

    private let recognitionQueue = DispatchQueue(
        label: "com.iashes.orbitpad.trackpad-gesture",
        qos: .userInteractive
    )
    private var preset: TrackpadGesturePreset = .disabled
    private var recognizer = TrackpadGestureRecognizer()
    private var recognitionGeneration: UInt = 0
    private var activeDeviceAddresses = Set<UInt>()

    private var frameworkHandle: UnsafeMutableRawPointer?
    private var functions: MultitouchFunctions?
    private var retainedDeviceList: CFArray?
    private var devices: [MTDeviceRef] = []
    private var status: Status = .disabled

    private init() {}

    func start(preset: TrackpadGesturePreset) {
        recognitionQueue.sync {
            recognitionGeneration &+= 1
            self.preset = preset
            recognizer.reset()
            activeDeviceAddresses.removeAll()
        }
        stopDevices()

        guard preset != .disabled else {
            publish(.disabled)
            return
        }
        guard loadFrameworkIfNeeded(), let functions else {
            publish(.unavailable)
            return
        }
        guard let list = functions.createDeviceList()?.takeRetainedValue(),
              CFArrayGetCount(list) > 0 else {
            publish(.unavailable)
            return
        }

        retainedDeviceList = list
        let availableDevices: [MTDeviceRef] = (0..<CFArrayGetCount(list)).compactMap { index in
            guard let value = CFArrayGetValueAtIndex(list, index) else { return nil }
            return UnsafeMutableRawPointer(mutating: value)
        }

        devices = availableDevices.filter { device in
            functions.registerFrameCallback(device, orbitPadTrackpadFrameCallback)
            guard functions.startDevice(device, 0) == 0 else {
                functions.unregisterFrameCallback?(device, orbitPadTrackpadFrameCallback)
                return false
            }
            return true
        }
        let addresses = Set(devices.map { UInt(bitPattern: $0) })
        recognitionQueue.sync {
            activeDeviceAddresses = addresses
        }
        publish(devices.isEmpty ? .failed : .running)
    }

    func update(_ preset: TrackpadGesturePreset) {
        start(preset: preset)
    }

    func retryIfNeeded(preset: TrackpadGesturePreset) {
        guard preset != .disabled else {
            if status != .disabled { start(preset: .disabled) }
            return
        }
        guard status != .running else { return }
        start(preset: preset)
    }

    func restartAfterWake(preset: TrackpadGesturePreset) {
        guard preset != .disabled else { return }
        start(preset: preset)
    }

    func stop() {
        recognitionQueue.sync {
            recognitionGeneration &+= 1
            preset = .disabled
            recognizer.reset()
            activeDeviceAddresses.removeAll()
        }
        stopDevices()
        publish(.disabled)
        if let frameworkHandle {
            dlclose(frameworkHandle)
            self.frameworkHandle = nil
            functions = nil
        }
    }

    func currentStatus() -> Status {
        status
    }

    fileprivate func receiveFrame(
        device: MTDeviceRef?,
        touches: UnsafeMutableRawPointer?,
        count: Int,
        timestamp: Double
    ) {
        guard let device else { return }
        let deviceAddress = UInt(bitPattern: device)
        let safeCount = min(max(count, 0), 16)
        var samples: [TrackpadTouchSample] = []
        samples.reserveCapacity(safeCount)

        if let touches {
            let typedTouches = touches.bindMemory(to: MTTouch.self, capacity: safeCount)
            for index in 0..<safeCount {
                let touch = typedTouches[index]
                guard touch.state == 3 || touch.state == 4 else { continue }
                samples.append(
                    TrackpadTouchSample(
                        id: touch.fingerID,
                        x: touch.normalizedVector.position.x,
                        y: touch.normalizedVector.position.y
                    )
                )
            }
        }

        recognitionQueue.async { [weak self] in
            guard let self,
                  activeDeviceAddresses.contains(deviceAddress) else { return }
            let generation = recognitionGeneration
            guard
                  let action = recognizer.consume(
                    samples: samples,
                    timestamp: timestamp,
                    preset: preset
                  ) else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self,
                      self.isCurrentGeneration(generation) else { return }
                self.onAction?(action)
            }
        }
    }

    private func isCurrentGeneration(_ generation: UInt) -> Bool {
        recognitionQueue.sync {
            recognitionGeneration == generation
        }
    }

    private func stopDevices() {
        guard let functions else {
            devices = []
            retainedDeviceList = nil
            return
        }
        for device in devices {
            _ = functions.stopDevice(device)
            functions.unregisterFrameCallback?(device, orbitPadTrackpadFrameCallback)
        }
        devices = []
        retainedDeviceList = nil
    }

    private func loadFrameworkIfNeeded() -> Bool {
        if functions != nil { return true }

        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let handle = dlopen(path, RTLD_NOW | RTLD_LOCAL) else { return false }

        guard let createDeviceList: MTDeviceCreateListFunction = symbol(
            "MTDeviceCreateList", in: handle
        ), let registerFrameCallback: MTRegisterFrameCallbackFunction = symbol(
            "MTRegisterContactFrameCallback", in: handle
        ), let startDevice: MTDeviceStartFunction = symbol(
            "MTDeviceStart", in: handle
        ), let stopDevice: MTDeviceStopFunction = symbol(
            "MTDeviceStop", in: handle
        ) else {
            dlclose(handle)
            return false
        }

        let unregister: MTUnregisterFrameCallbackFunction? = symbol(
            "MTUnregisterContactFrameCallback", in: handle
        )
        frameworkHandle = handle
        functions = MultitouchFunctions(
            createDeviceList: createDeviceList,
            registerFrameCallback: registerFrameCallback,
            unregisterFrameCallback: unregister,
            startDevice: startDevice,
            stopDevice: stopDevice
        )
        return true
    }

    private func publish(_ next: Status) {
        guard status != next else { return }
        status = next
        DispatchQueue.main.async { [weak self] in
            self?.onStatusChange?(next)
        }
    }

    private func symbol<T>(_ name: String, in handle: UnsafeMutableRawPointer) -> T? {
        guard let pointer = dlsym(handle, name) else { return nil }
        return unsafeBitCast(pointer, to: T.self)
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

        let currentCentroid = centroid(of: samples)
        guard let requiredTouchCount = requiredTouchCount(for: preset),
              samples.count == requiredTouchCount,
              !didTrigger else {
            return nil
        }

        let radius = meanRadius(of: samples, around: currentCentroid)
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

private struct MTPoint {
    var x: Float
    var y: Float
}

private struct MTVector {
    var position: MTPoint
    var velocity: MTPoint
}

private struct MTTouch {
    var frame: Int32
    var timestamp: Double
    var pathIndex: Int32
    var state: UInt32
    var fingerID: Int32
    var handID: Int32
    var normalizedVector: MTVector
    var zTotal: Float
    var field9: Int32
    var angle: Float
    var majorAxis: Float
    var minorAxis: Float
    var absoluteVector: MTVector
    var field14: Int32
    var field15: Int32
    var zDensity: Float
}

private typealias MTDeviceRef = UnsafeMutableRawPointer
private typealias MTFrameCallbackFunction = @convention(c) (
    MTDeviceRef?,
    UnsafeMutableRawPointer?,
    Int,
    Double,
    Int
) -> Void
private typealias MTDeviceCreateListFunction = @convention(c) () -> Unmanaged<CFArray>?
private typealias MTRegisterFrameCallbackFunction = @convention(c) (
    MTDeviceRef,
    MTFrameCallbackFunction
) -> Void
private typealias MTUnregisterFrameCallbackFunction = @convention(c) (
    MTDeviceRef,
    MTFrameCallbackFunction
) -> Void
private typealias MTDeviceStartFunction = @convention(c) (MTDeviceRef, Int32) -> Int32
private typealias MTDeviceStopFunction = @convention(c) (MTDeviceRef) -> Int32

private struct MultitouchFunctions {
    let createDeviceList: MTDeviceCreateListFunction
    let registerFrameCallback: MTRegisterFrameCallbackFunction
    let unregisterFrameCallback: MTUnregisterFrameCallbackFunction?
    let startDevice: MTDeviceStartFunction
    let stopDevice: MTDeviceStopFunction
}

private let orbitPadTrackpadFrameCallback: MTFrameCallbackFunction = {
    device, touches, count, timestamp, _ in
    TrackpadGestureService.shared.receiveFrame(
        device: device,
        touches: touches,
        count: count,
        timestamp: timestamp
    )
}
