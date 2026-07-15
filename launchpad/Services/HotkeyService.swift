//
//  HotkeyService.swift
//  OrbitPad
//
//  Global + local keyboard monitoring for the optional toggle hotkey.
//
//  A CGEvent tap is used when available so the selected shortcut is captured
//  before other apps see it. If macOS refuses the tap, NSEvent monitors remain
//  as a non-overriding fallback.
//

import AppKit
import ApplicationServices
import Foundation

/// Describes a hotkey combination.
struct Hotkey: Codable, Equatable {
    var keyCode: UInt32       // virtual key code
    var modifiers: UInt32     // carbon-style modifier flags (0 = no modifiers)

    /// Default F4 (Launchpad key on Apple keyboards).
    static let defaultF4 = Hotkey(keyCode: 0x76, modifiers: 0)
}

final class HotkeyService {
    static let shared = HotkeyService()

    enum PermissionState: Equatable {
        case granted
        case required
    }

    var onToggle: (() -> Void)?

    private var localMonitor: Any?
    private var globalMonitor: Any?
    private var eventTap: CFMachPort?
    private var eventTapSource: CFRunLoopSource?
    private var current: Hotkey?

    /// `NX_KEYTYPE_LAUNCH_PANEL` from the public IOKit hidsystem headers.
    /// Apple keyboards can emit this consumer-key event instead of a normal
    /// F4 keyDown when the top row controls system features.
    private let launchPanelKeyType = 13
    private let auxiliaryControlButtonsSubtype: Int16 = 8
    private let specialKeyDownState = 0x0A
    private let systemDefinedCGEventRawValue: UInt32 = 14

    private init() {}

    /// Begin listening. Call once at app launch.
    func start(initial: Hotkey? = nil) {
        current = initial
        rebuildEventTap()
        guard localMonitor == nil, globalMonitor == nil else { return }
        localMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.keyDown, .systemDefined]
        ) { [weak self] event in
            guard let self else { return event }
            if event.type == .systemDefined, self.eventTap == nil {
                return event
            }
            if self.matchesAny(event) {
                self.onToggle?()
                return nil // swallow
            }
            return event
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.keyDown, .systemDefined]
        ) { [weak self] event in
            guard let self else { return }
            if event.type == .systemDefined, self.eventTap == nil {
                return
            }
            if self.matchesAny(event) {
                DispatchQueue.main.async { self.onToggle?() }
            }
        }
    }

    /// Swap the active hotkey at runtime.
    func update(_ hotkey: Hotkey?) {
        current = hotkey
        rebuildEventTap()
    }

    /// Stop everything (used on terminate).
    func stop() {
        destroyEventTap()
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        localMonitor = nil
        globalMonitor = nil
    }

    var permissionState: PermissionState {
        CGPreflightListenEventAccess() ? .granted : .required
    }

    var accessibilityPermissionState: PermissionState {
        AXIsProcessTrusted() ? .granted : .required
    }

    var canOverrideSystemShortcut: Bool {
        permissionState == .granted
            && accessibilityPermissionState == .granted
            && eventTap != nil
    }

    /// Called only from an explicit settings action. Requesting access during
    /// launch is disruptive and can make the first presentation feel stalled.
    @discardableResult
    func requestInputMonitoringPermission() -> Bool {
        CGRequestListenEventAccess()
    }

    /// An active event tap is required to consume F4 before macOS handles it.
    /// Accessibility is requested only after a deliberate settings action.
    @discardableResult
    func requestAccessibilityPermission() -> Bool {
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
    }

    func refreshPermissions() {
        rebuildEventTap()
    }

    private func rebuildEventTap() {
        destroyEventTap()
        guard current != nil else { return }

        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
            | CGEventMask(1 << systemDefinedCGEventRawValue)
        let callback: CGEventTapCallBack = { proxy, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let service = Unmanaged<HotkeyService>.fromOpaque(userInfo).takeUnretainedValue()

            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = service.eventTap {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }
                return Unmanaged.passUnretained(event)
            }

            guard (type == .keyDown || type.rawValue == service.systemDefinedCGEventRawValue),
                  service.matchesAny(event) else {
                return Unmanaged.passUnretained(event)
            }

            DispatchQueue.main.async {
                service.onToggle?()
            }
            return nil
        }

        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        // Session-level taps are available to a trusted normal user process.
        // HID-level active taps are reserved for root and silently fail here.
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: userInfo
        ) else {
            return
        }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            return
        }

        eventTap = tap
        eventTapSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func destroyEventTap() {
        if let source = eventTapSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        if let eventTap {
            CFMachPortInvalidate(eventTap)
        }
        eventTapSource = nil
        eventTap = nil
    }

    private func matches(_ event: CGEvent) -> Bool {
        guard let current else { return false }
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        guard !isRepeat else { return false }

        let keyCode = UInt32(event.getIntegerValueField(.keyboardEventKeycode))
        guard keyCode == current.keyCode else { return false }

        if current.modifiers == 0 {
            return carbonModifiers(from: event.flags) == 0
        }
        return carbonModifiers(from: event.flags) == current.modifiers
    }

    private func matches(_ event: NSEvent) -> Bool {
        guard let current else { return false }
        guard !event.isARepeat else { return false }
        // Function keys don't carry useful modifier flags; match by keycode only
        // when the configured modifiers are 0.
        if current.modifiers == 0 {
            return event.keyCode == UInt16(current.keyCode)
                && carbonModifiers(from: event.modifierFlags) == 0
        }
        return event.keyCode == UInt16(current.keyCode)
            && carbonModifiers(from: event.modifierFlags) == current.modifiers
    }

    private func matchesAny(_ event: CGEvent) -> Bool {
        if event.type == .keyDown {
            return matches(event)
        }
        guard event.type.rawValue == systemDefinedCGEventRawValue,
              let nsEvent = NSEvent(cgEvent: event) else { return false }
        return matchesLaunchPanelKey(nsEvent)
    }

    private func matchesAny(_ event: NSEvent) -> Bool {
        switch event.type {
        case .keyDown:
            return matches(event)
        case .systemDefined:
            return matchesLaunchPanelKey(event)
        default:
            return false
        }
    }

    private func matchesLaunchPanelKey(_ event: NSEvent) -> Bool {
        guard current == .defaultF4,
              event.type == .systemDefined,
              event.subtype.rawValue == auxiliaryControlButtonsSubtype else {
            return false
        }

        let data = event.data1
        let keyType = (data & 0xFFFF_0000) >> 16
        let keyState = (data & 0x0000_FF00) >> 8
        let isRepeat = (data & 0x1) != 0
        return keyType == launchPanelKeyType
            && keyState == specialKeyDownState
            && !isRepeat
    }

    private func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.command) { result |= 0x0100 }
        if flags.contains(.option)  { result |= 0x0800 }
        if flags.contains(.control) { result |= 0x1000 }
        if flags.contains(.shift)   { result |= 0x0200 }
        return result
    }

    private func carbonModifiers(from flags: CGEventFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.maskCommand) { result |= 0x0100 }
        if flags.contains(.maskAlternate) { result |= 0x0800 }
        if flags.contains(.maskControl) { result |= 0x1000 }
        if flags.contains(.maskShift) { result |= 0x0200 }
        return result
    }
}
