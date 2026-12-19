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
    let language: AppSettings.Language
    let idleTitle: String
    let recordingTitle: String
    let onChange: (Hotkey?) -> Void
    let onRecordingChanged: (Bool) -> Void

    func makeNSView(context: Context) -> ShortcutRecorderButton {
        ShortcutRecorderButton()
    }

    func updateNSView(_ button: ShortcutRecorderButton, context: Context) {
        button.language = language
        button.setAccessibilityLabel(idleTitle)
        button.setAccessibilityIdentifier("settings.recordShortcut")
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
    var language: AppSettings.Language = .system
    var onChange: ((Hotkey?) -> Void)?
    var onRecordingChanged: ((Bool) -> Void)?
    var idleTitle = AppSettings.currentText(.recordShortcut)
    var recordingTitle = AppSettings.currentText(.recordingShortcut)

    private var displayedHotkey: Hotkey?
    private(set) var isRecording = false
    private var outsideClick: Any?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        font = .systemFont(ofSize: 13, weight: .semibold)
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(beginRecording)
        focusRingType = .default
        translatesAutoresizingMaskIntoConstraints = false
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }

    func updateDisplayedHotkey(_ hotkey: Hotkey?) {
        displayedHotkey = hotkey
        refreshTitle()
    }

    private func refreshTitle() {
        title = isRecording ? recordingTitle : displayedHotkey?.displayName(in: language) ?? idleTitle
        image = NSImage(systemSymbolName: isRecording ? "keyboard" : "pencil", accessibilityDescription: nil)
        imagePosition = .imageLeading
        imageHugsTitle = true
        contentTintColor = isRecording ? .controlAccentColor : .labelColor
        setAccessibilityValue(title)
    }

    @objc private func beginRecording() {
        guard let window else { return }
        if isRecording { window.makeFirstResponder(nil); return }
        guard window.makeFirstResponder(self) else { return }
        NotificationCenter.default.addObserver(self, selector: #selector(windowResignedKey(_:)),
                                               name: NSWindow.didResignKeyNotification, object: window)
        isRecording = true
        outsideClick = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, let window = self.window else { return event }
            if event.window !== window || !bounds.contains(convert(event.locationInWindow, from: nil)) {
                window.makeFirstResponder(nil)
            }
            return event
        }
        refreshTitle()
        onRecordingChanged?(true)
    }

    @objc private func windowResignedKey(_ notification: Notification) {
        cancelRecording()
    }

    override func resignFirstResponder() -> Bool {
        let result = super.resignFirstResponder()
        if result { cancelRecording() }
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

        guard !event.isARepeat else { return }
        let modifiers = carbonModifiers(from: event.modifierFlags)
        switch event.keyCode {
        case 0x35: // Escape
            window?.makeFirstResponder(nil)
            return
        case 0x33 where modifiers == 0, 0x75 where modifiers == 0:
            finishRecording(nil)
            return
        default:
            break
        }

        let keyCode = UInt32(event.keyCode)
        guard modifiers != 0 || Hotkey.functionKeyCodes.contains(keyCode) else {
            NSSound.beep()
            return
        }
        finishRecording(Hotkey(keyCode: keyCode, modifiers: modifiers))
    }

    func cancelRecording() {
        guard isRecording else { return }
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        if let outsideClick { NSEvent.removeMonitor(outsideClick) }
        outsideClick = nil
        isRecording = false
        refreshTitle()
        onRecordingChanged?(false)
    }

    private func finishRecording(_ hotkey: Hotkey?) {
        displayedHotkey = hotkey
        onChange?(hotkey)
        cancelRecording()
        window?.makeFirstResponder(nil)
    }

    private func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.command) { result |= 0x0100 }
        if flags.contains(.option) { result |= 0x0800 }
        if flags.contains(.control) { result |= 0x1000 }
        if flags.contains(.shift) { result |= 0x0200 }
        return result
    }

}
