//
//  ShortcutRecorderView.swift
//  OrbitPad
//
//  Native key recorder used by the shortcut settings pane.
//

import AppKit
import SwiftUI

struct ShortcutRecorderView: NSViewRepresentable {
    let hotkey: Hotkey?
    let idleTitle: String
    let recordingTitle: String
    let onChange: (Hotkey?) -> Void
    let onRecordingChanged: (Bool) -> Void

    func makeNSView(context: Context) -> ShortcutRecorderButton {
        let button = ShortcutRecorderButton()
        button.onChange = onChange
        button.idleTitle = idleTitle
        button.recordingTitle = recordingTitle
        button.onRecordingChanged = onRecordingChanged
        button.updateDisplayedHotkey(hotkey)
        return button
    }

    func updateNSView(_ button: ShortcutRecorderButton, context: Context) {
        button.onChange = onChange
        button.idleTitle = idleTitle
        button.recordingTitle = recordingTitle
        button.onRecordingChanged = onRecordingChanged
        button.updateDisplayedHotkey(hotkey)
    }

    static func dismantleNSView(_ button: ShortcutRecorderButton, coordinator: ()) {
        button.cancelRecording()
    }
}

final class ShortcutRecorderButton: NSButton {
    var onChange: ((Hotkey?) -> Void)?
    var onRecordingChanged: ((Bool) -> Void)?
    var idleTitle = "Record Shortcut"
    var recordingTitle = "Press shortcut…"

    private var displayedHotkey: Hotkey?
    private var isRecording = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        bezelStyle = .rounded
        controlSize = .regular
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(beginRecording)
        focusRingType = .default
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(greaterThanOrEqualToConstant: 150).isActive = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }

    func updateDisplayedHotkey(_ hotkey: Hotkey?) {
        displayedHotkey = hotkey
        guard !isRecording else { return }
        title = hotkey?.displayName ?? idleTitle
    }

    @objc private func beginRecording() {
        guard !isRecording else { return }
        isRecording = true
        title = recordingTitle
        onRecordingChanged?(true)
        window?.makeFirstResponder(self)
    }

    override func resignFirstResponder() -> Bool {
        let wasRecording = isRecording
        let result = super.resignFirstResponder()
        if result, wasRecording {
            isRecording = false
            title = displayedHotkey?.displayName ?? idleTitle
            onRecordingChanged?(false)
        }
        return result
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording else { return super.performKeyEquivalent(with: event) }
        keyDown(with: event)
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }

        switch event.keyCode {
        case 0x35: // Escape
            window?.makeFirstResponder(nil)
            return
        case 0x33, 0x75: // Delete / Forward Delete
            finishRecording(nil)
            return
        default:
            break
        }

        let modifiers = carbonModifiers(from: event.modifierFlags)
        let keyCode = UInt32(event.keyCode)
        guard modifiers != 0 || Self.functionKeyCodes.contains(keyCode) else {
            NSSound.beep()
            return
        }
        finishRecording(Hotkey(keyCode: keyCode, modifiers: modifiers))
    }

    func cancelRecording() {
        guard isRecording else { return }
        isRecording = false
        title = displayedHotkey?.displayName ?? idleTitle
        onRecordingChanged?(false)
    }

    private func finishRecording(_ hotkey: Hotkey?) {
        displayedHotkey = hotkey
        isRecording = false
        title = hotkey?.displayName ?? idleTitle
        onRecordingChanged?(false)
        window?.makeFirstResponder(nil)
        DispatchQueue.main.async { [weak self] in
            self?.onChange?(hotkey)
        }
    }

    private func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.command) { result |= 0x0100 }
        if flags.contains(.option) { result |= 0x0800 }
        if flags.contains(.control) { result |= 0x1000 }
        if flags.contains(.shift) { result |= 0x0200 }
        return result
    }

    private static let functionKeyCodes: Set<UInt32> = [
        0x7A, 0x78, 0x63, 0x76, 0x60, 0x61,
        0x62, 0x64, 0x65, 0x6D, 0x67, 0x6F
    ]
}
