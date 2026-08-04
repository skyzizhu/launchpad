//
//  HotkeyService.swift
//  OrbitPad
//
//  Registers the optional global toggle shortcut with the public Carbon HotKey
//  API. Registration never requests Accessibility or Input Monitoring access.
//

import AppKit
import Carbon.HIToolbox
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

    enum RegistrationState: Equatable {
        case inactive
        case registered
        case unavailable(OSStatus)
    }

    var onToggle: (() -> Void)?
    var onDiagnostic: ((String) -> Void)?

    private static let hotKeySignature: OSType = 0x4C535043 // "LSPC"
    private static let hotKeyIdentifier: UInt32 = 1

    private var eventHandler: EventHandlerRef?
    private var registeredHotKey: EventHotKeyRef?
    private var current: Hotkey?
    private var isSuspended = false
    private var lastToggleUptime: TimeInterval = -.infinity
    private let duplicateTriggerSuppressionInterval: TimeInterval = 0.08

    private(set) var registrationState: RegistrationState = .inactive

    private init() {}

    /// Begin listening. Call once at app launch.
    func start(initial: Hotkey? = nil) {
        current = initial
        installEventHandlerIfNeeded()
        registerCurrentHotKey()
    }

    /// Swap the active hotkey at runtime.
    func update(_ hotkey: Hotkey?) {
        current = hotkey
        registerCurrentHotKey()
    }

    /// Temporarily pause matching while the settings recorder owns keyboard
    /// focus. Without this, pressing the currently configured shortcut while
    /// recording a replacement can toggle OrbitPad before AppKit sees it.
    func setSuspended(_ suspended: Bool) {
        guard isSuspended != suspended else { return }
        isSuspended = suspended
        if suspended {
            unregisterCurrentHotKey()
        } else {
            registerCurrentHotKey()
        }
    }

    /// Stop everything (used on terminate).
    func stop() {
        unregisterCurrentHotKey()
        if let eventHandler {
            RemoveEventHandler(eventHandler)
        }
        eventHandler = nil
    }

    var isRegistered: Bool {
        registrationState == .registered
    }

    private func installEventHandlerIfNeeded() {
        guard eventHandler == nil else { return }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let callback: EventHandlerUPP = { _, event, userInfo in
            guard let event, let userInfo else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == noErr,
                  hotKeyID.signature == HotkeyService.hotKeySignature,
                  hotKeyID.id == HotkeyService.hotKeyIdentifier else {
                return OSStatus(eventNotHandledErr)
            }
            let service = Unmanaged<HotkeyService>
                .fromOpaque(userInfo)
                .takeUnretainedValue()
            service.requestToggle()
            return noErr
        }
        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            userInfo,
            &eventHandler
        )
        if status != noErr {
            registrationState = .unavailable(status)
            onDiagnostic?("hotkey event handler installation failed: \(status)")
        }
    }

    private func registerCurrentHotKey() {
        unregisterCurrentHotKey()
        guard !isSuspended, let current else {
            registrationState = .inactive
            onDiagnostic?("global shortcut disabled")
            return
        }
        installEventHandlerIfNeeded()
        guard eventHandler != nil else { return }

        var reference: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(
            signature: Self.hotKeySignature,
            id: Self.hotKeyIdentifier
        )
        let status = RegisterEventHotKey(
            current.keyCode,
            current.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &reference
        )
        guard status == noErr, let reference else {
            registrationState = .unavailable(status)
            onDiagnostic?("unable to register \(current.displayName): \(status)")
            return
        }
        registeredHotKey = reference
        registrationState = .registered
        onDiagnostic?("registered \(current.displayName) with public HotKey API")
    }

    private func unregisterCurrentHotKey() {
        guard let registeredHotKey else { return }
        UnregisterEventHotKey(registeredHotKey)
        self.registeredHotKey = nil
        registrationState = .inactive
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

}
