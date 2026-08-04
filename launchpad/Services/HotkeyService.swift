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

    /// Bare F4 remains available to the custom recorder and legacy migration.
    static let defaultF4 = Hotkey(keyCode: 0x76, modifiers: 0)
    static let commandF4 = Hotkey(keyCode: 0x76, modifiers: 0x0100)
    static let commandSpace = Hotkey(keyCode: 0x31, modifiers: 0x0100)

    var displayName: String {
        var parts = [String]()
        if modifiers & 0x1000 != 0 { parts.append("⌃") }
        if modifiers & 0x0800 != 0 { parts.append("⌥") }
        if modifiers & 0x0200 != 0 { parts.append("⇧") }
        if modifiers & 0x0100 != 0 { parts.append("⌘") }
        parts.append(Self.keyName(for: keyCode))
        return parts.joined()
    }

    var isLikelySystemShortcut: Bool {
        let command = modifiers & 0x0100 != 0
        let control = modifiers & 0x1000 != 0
        let option = modifiers & 0x0800 != 0

        if keyCode == 0x31, command || control { return true }
        if keyCode == 0x30, command { return true }
        if keyCode == 0x32, command { return true }
        if command, [0x0C, 0x0D, 0x04, 0x2E].contains(keyCode) { return true }
        return option && command && keyCode == 0x31
    }

    private static func keyName(for keyCode: UInt32) -> String {
        let names: [UInt32: String] = [
            0x00: "A", 0x01: "S", 0x02: "D", 0x03: "F", 0x04: "H",
            0x05: "G", 0x06: "Z", 0x07: "X", 0x08: "C", 0x09: "V",
            0x0B: "B", 0x0C: "Q", 0x0D: "W", 0x0E: "E", 0x0F: "R",
            0x10: "Y", 0x11: "T", 0x12: "1", 0x13: "2", 0x14: "3",
            0x15: "4", 0x16: "6", 0x17: "5", 0x18: "=", 0x19: "9",
            0x1A: "7", 0x1B: "-", 0x1C: "8", 0x1D: "0", 0x1E: "]",
            0x1F: "O", 0x20: "U", 0x21: "[", 0x22: "I", 0x23: "P",
            0x25: "L", 0x26: "J", 0x27: "'", 0x28: "K", 0x29: ";",
            0x2A: "\\", 0x2B: ",", 0x2C: "/", 0x2D: "N", 0x2E: "M",
            0x24: "↩", 0x2F: ".", 0x30: "Tab", 0x31: "Space",
            0x32: "`", 0x33: "⌫", 0x35: "Esc",
            0x7B: "←", 0x7C: "→", 0x7D: "↓", 0x7E: "↑",
            0x7A: "F1", 0x78: "F2", 0x63: "F3", 0x76: "F4",
            0x60: "F5", 0x61: "F6", 0x62: "F7", 0x64: "F8",
            0x65: "F9", 0x6D: "F10", 0x67: "F11", 0x6F: "F12"
        ]
        return names[keyCode] ?? String(format: "Key %u", keyCode)
    }
}

final class HotkeyService {
    static let shared = HotkeyService()

    enum PermissionState: Equatable {
        case granted
        case required
    }

    var onToggle: (() -> Void)?
    var onDiagnostic: ((String) -> Void)?

    private var localMonitor: Any?
    private var globalMonitor: Any?
    private var eventTap: CFMachPort?
    private var eventTapSource: CFRunLoopSource?
    private var current: Hotkey?
    private var isSuspended = false
    private var lastToggleUptime: TimeInterval = -.infinity

    /// `NX_KEYTYPE_LAUNCH_PANEL` from the public IOKit hidsystem headers.
    /// Apple keyboards can emit this consumer-key event instead of a normal
    /// F4 keyDown when the top row controls system features.
    private let auxiliaryControlButtonsSubtype: Int16 = 8
    private let systemDefinedCGEventRawValue: UInt32 = 14
    private let duplicateTriggerSuppressionInterval: TimeInterval = 0.08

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
            if self.matchesAny(event) {
                self.requestToggle()
                return nil // swallow
            }
            return event
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.keyDown, .systemDefined]
        ) { [weak self] event in
            guard let self else { return }
            if self.matchesAny(event) {
                self.requestToggle()
            }
        }
    }

    /// Swap the active hotkey at runtime.
    func update(_ hotkey: Hotkey?) {
        current = hotkey
        rebuildEventTap()
    }

    /// Temporarily pause matching while the settings recorder owns keyboard
    /// focus. Without this, pressing the currently configured shortcut while
    /// recording a replacement can toggle OrbitPad before AppKit sees it.
    func setSuspended(_ suspended: Bool) {
        isSuspended = suspended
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
        accessibilityPermissionState == .granted
            && eventTap.map { CGEvent.tapIsEnabled(tap: $0) } == true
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
        guard let current else {
            onDiagnostic?("event tap disabled: no shortcut selected")
            return
        }
        onDiagnostic?(
            "rebuilding event tap for \(current.displayName); accessibility=\(AXIsProcessTrusted()), inputMonitoring=\(CGPreflightListenEventAccess())"
        )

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

            let isRelevantType = type == .keyDown || type.rawValue == service.systemDefinedCGEventRawValue
            let matched = isRelevantType && service.matchesAny(event)
            if service.current == .defaultF4,
               type.rawValue == service.systemDefinedCGEventRawValue,
               let nsEvent = NSEvent(cgEvent: event),
               nsEvent.subtype.rawValue == service.auxiliaryControlButtonsSubtype {
                service.onDiagnostic?(
                    "system-defined key: subtype=\(nsEvent.subtype.rawValue), data1=\(nsEvent.data1), matched=\(matched)"
                )
            }

            guard matched else {
                return Unmanaged.passUnretained(event)
            }

            service.onDiagnostic?("captured \(service.current?.displayName ?? "shortcut")")
            service.requestToggle()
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
            onDiagnostic?("event tap creation failed")
            return
        }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            onDiagnostic?("event tap run-loop source creation failed")
            return
        }

        eventTap = tap
        eventTapSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        onDiagnostic?("event tap active=\(CGEvent.tapIsEnabled(tap: tap))")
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
        let modifiers = carbonModifiers(from: event.flags)
        guard !Self.shouldPassThroughCommandSpace(
            current: current,
            keyCode: keyCode,
            modifiers: modifiers
        ) else { return false }
        guard keyCode == current.keyCode else { return false }

        if current.modifiers == 0 {
            return modifiers == 0
        }
        return modifiers == current.modifiers
    }

    private func matches(_ event: NSEvent) -> Bool {
        guard let current else { return false }
        guard !event.isARepeat else { return false }
        let keyCode = UInt32(event.keyCode)
        let modifiers = carbonModifiers(from: event.modifierFlags)
        guard !Self.shouldPassThroughCommandSpace(
            current: current,
            keyCode: keyCode,
            modifiers: modifiers
        ) else { return false }
        // Function keys don't carry useful modifier flags; match by keycode only
        // when the configured modifiers are 0.
        if current.modifiers == 0 {
            return keyCode == current.keyCode && modifiers == 0
        }
        return keyCode == current.keyCode && modifiers == current.modifiers
    }

    /// Command-Space belongs to macOS (Spotlight or input-source switching) by
    /// default. It may be consumed only when the user explicitly records that
    /// exact combination as LaunchSpace's active shortcut.
    static func shouldPassThroughCommandSpace(
        current: Hotkey?,
        keyCode: UInt32,
        modifiers: UInt32
    ) -> Bool {
        keyCode == Hotkey.commandSpace.keyCode
            && modifiers == Hotkey.commandSpace.modifiers
            && current != .commandSpace
    }

    private func matchesAny(_ event: CGEvent) -> Bool {
        guard !isSuspended else { return false }
        if event.type == .keyDown {
            return matches(event)
        }
        guard event.type.rawValue == systemDefinedCGEventRawValue,
              let nsEvent = NSEvent(cgEvent: event) else { return false }
        return matchesLaunchPanelKey(nsEvent)
    }

    private func matchesAny(_ event: NSEvent) -> Bool {
        guard !isSuspended else { return false }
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
        event.type == .systemDefined && Self.matchesLaunchPanelKey(
            current: current,
            subtype: event.subtype.rawValue,
            data: event.data1,
            modifiers: carbonModifiers(from: event.modifierFlags)
        )
    }

    static func matchesLaunchPanelKey(
        current: Hotkey?,
        subtype: Int16,
        data: Int,
        modifiers: UInt32 = 0
    ) -> Bool {
        guard let current,
              current.keyCode == Hotkey.defaultF4.keyCode,
              current.modifiers == modifiers,
              subtype == 8 else { return false }
        let keyType = (data & 0xFFFF_0000) >> 16
        let keyState = (data & 0x0000_FF00) >> 8
        let isRepeat = (data & 0x1) != 0
        // NX_KEYTYPE_LAUNCH_PANEL is 13. Key type 4 is Caps Lock, so accepting
        // it here would make the configured F4 shortcut toggle on case changes.
        return keyType == 13
            && keyState == 0x0A
            && !isRepeat
    }

    private func requestToggle() {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isSuspended else { return }
            let now = ProcessInfo.processInfo.systemUptime
            guard now - self.lastToggleUptime >= self.duplicateTriggerSuppressionInterval else {
                self.onDiagnostic?("ignored duplicate \(self.current?.displayName ?? "shortcut") event")
                return
            }
            self.lastToggleUptime = now
            self.onToggle?()
        }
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
