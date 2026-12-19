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
import Synchronization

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

@MainActor
final class TrackpadGestureService {
    enum Status: Equatable, Sendable {
        case disabled
        case running
        case receiving
        case unavailable
        case failed
    }

    static let shared = TrackpadGestureService()

    var onAction: ((TrackpadGestureAction) -> Void)?
    var onStatusChange: ((Status) -> Void)?

    nonisolated private static let recognition = Mutex(TrackpadFrameRouter())

    private var frameworkHandle: UnsafeMutableRawPointer?
    private var functions: MultitouchFunctions?
    private var retainedDeviceList: CFArray?
    private var devices: [MTDeviceRef] = []
    private var status: Status = .disabled
    private let deviceMonitor = TrackpadDeviceMonitor()
    private var activePreset: TrackpadGesturePreset = .disabled
    private var reconnect: Task<Void, Never>?

    private init() {}

    func start(preset: TrackpadGesturePreset) {
        reconnect?.cancel()
        reconnect = nil
        activePreset = preset
        Self.recognition.withLock { $0.configure(.disabled, devices: []) }
        stopDevices()

        guard preset != .disabled else {
            deviceMonitor.stop()
            publish(.disabled)
            return
        }
        deviceMonitor.start()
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

        let mouseFamilies = TrackpadDeviceMonitor.mouseFamilies()
        let trackpads = availableDevices.filter { device in
            var family: Int32 = 0
            guard functions.familyID?(device, &family) == 0 else { return true }
            return !mouseFamilies.contains(family)
        }
        guard !trackpads.isEmpty else { publish(.unavailable); return }
        devices = trackpads.filter { device in
            functions.registerFrameCallback(device, orbitPadTrackpadFrameCallback)
            guard functions.startDevice(device, 0) == 0 else {
                functions.unregisterFrameCallback?(device, orbitPadTrackpadFrameCallback)
                return false
            }
            return true
        }
        let addresses = Set(devices.map { UInt(bitPattern: $0) })
        Self.recognition.withLock { $0.configure(preset, devices: addresses) }
        publish(devices.isEmpty ? .failed : .running)
    }

    func update(_ preset: TrackpadGesturePreset) {
        start(preset: preset)
    }

    func deviceListChanged() {
        guard activePreset != .disabled else { return }
        reconnect?.cancel()
        reconnect = Task { [weak self] in
            // Allow the Bluetooth transport and the multitouch driver to settle.
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            guard let self, activePreset != .disabled else { return }
            reconnect = nil
            start(preset: activePreset)
        }
    }

    func retryIfNeeded(preset: TrackpadGesturePreset) {
        guard preset != .disabled else {
            if status != .disabled { start(preset: .disabled) }
            return
        }
        if (status == .running || status == .receiving), preset == activePreset, deviceMonitor.isMonitoring { return }
        start(preset: preset)
    }

    func restartAfterWake(preset: TrackpadGesturePreset) {
        guard preset != .disabled || activePreset != .disabled else { return }
        start(preset: preset)
    }

    func stop() {
        start(preset: .disabled)
        if let frameworkHandle {
            dlclose(frameworkHandle)
            self.frameworkHandle = nil
            functions = nil
        }
    }

    func currentStatus() -> Status {
        status
    }

    nonisolated fileprivate static func receiveFrame(
        device: MTDeviceRef?,
        touches: UnsafeMutableRawPointer?,
        count: Int,
        timestamp: Double
    ) {
        guard let device, (0...16).contains(count), timestamp.isFinite else { return }
        let deviceAddress = UInt(bitPattern: device)
        var samples: [TrackpadTouchSample] = []
        samples.reserveCapacity(count)

        if let touches, count > 0 {
            let typedTouches = touches.assumingMemoryBound(to: MTTouch.self)
            for index in 0..<count {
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

        // No per-frame queue backlog. Never call AppKit or device APIs under the lock.
        let result = recognition.withLock { router -> (generation: UInt, action: TrackpadGestureAction?)? in
            let hadTouch = router.receivedTouch
            let action = router.consume(device: deviceAddress, samples: samples, timestamp: timestamp)?.action
            // Report the first valid contact once per connection. Ordinary
            // motion after that stays entirely off the main actor.
            guard action != nil || (!hadTouch && router.receivedTouch) else { return nil }
            return (router.generation, action)
        }
        guard let result else { return }
        Task { @MainActor in
            guard recognition.withLock({ $0.generation }) == result.generation else { return }
            if let action = result.action {
                shared.onAction?(action)
            } else {
                shared.publish(.receiving)
            }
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
            familyID: symbol("MTDeviceGetFamilyID", in: handle),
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
            guard let self, status == next else { return }
            onStatusChange?(next)
        }
    }

    private func symbol<T>(_ name: String, in handle: UnsafeMutableRawPointer) -> T? {
        guard let pointer = dlsym(handle, name) else { return nil }
        return unsafeBitCast(pointer, to: T.self)
    }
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
    let familyID: (@convention(c) (MTDeviceRef, UnsafeMutablePointer<Int32>) -> Int32)?
    let registerFrameCallback: MTRegisterFrameCallbackFunction
    let unregisterFrameCallback: MTUnregisterFrameCallbackFunction?
    let startDevice: MTDeviceStartFunction
    let stopDevice: MTDeviceStopFunction
}

private let orbitPadTrackpadFrameCallback: MTFrameCallbackFunction = {
    device, touches, count, timestamp, _ in
    TrackpadGestureService.receiveFrame(
        device: device,
        touches: touches,
        count: count,
        timestamp: timestamp
    )
}
