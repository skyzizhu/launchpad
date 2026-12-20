import AppKit

/// Handles keys belonging to the launcher panel after menu commands and the
/// shortcut recorder have had first refusal. Returning false lets AppKit edit text.
@MainActor
struct LauncherKeyboard {
    let viewModel: OrbitPadViewModel
    let settings: AppSettings

    func handle(_ event: NSEvent, in panel: OrbitPadPanel, commandOnly: Bool, dismiss: () -> Void) -> Bool {
        guard panel.isVisible, !panel.isClosing, panel.attachedSheet == nil else { return false }
        // Escape can arrive while the nonactivating panel is becoming key.
        let launcherEscape = event.keyCode == 53 &&
            (event.window === panel || (event.window == nil && NSApp.keyWindow == nil))
        guard panel.isKeyWindow || launcherEscape else { return false }
        // Navigation and type-to-search can replace the content beneath a
        // stationary pointer before AppKit sees a scroll or mouse event.
        if !event.isARepeat { OrbitPadPanel.dismissToolTips() }
        // Holding Escape must not dismiss the next layer after cancelling a rename.
        if event.keyCode == 53, event.isARepeat { return true }
        if viewModel.hasActiveDrag {
            if event.keyCode == 53 { NotificationCenter.default.post(name: .orbitPadEscape, object: nil) }
            // Do not let type-to-search or keyboard navigation replace the grid under a drag.
            return true
        }
        // Let the input method consume arrows, Return and Escape during composition.
        if let editor = panel.firstResponder as? NSTextView, editor.hasMarkedText() {
            return false
        }
        if commandOnly, event.keyCode == 13 {
            dismiss()
            return true
        }

        if commandOnly, viewModel.openFolder == nil,
           event.charactersIgnoringModifiers?.lowercased() == "f" {
            NotificationCenter.default.post(name: .orbitPadFocusSearch, object: nil)
            return true
        }

        if event.keyCode == 48,
           viewModel.openFolder == nil,
           !viewModel.searchQuery.isEmpty,
           event.modifierFlags.intersection([.command, .option, .control]).isEmpty {
            viewModel.advanceSearchSelection(reverse: event.modifierFlags.contains(.shift))
            return true
        }

        let textInputActive = isTextInputActive(in: panel)
        if textInputActive, commandOnly,
           (event.keyCode == 0 || event.charactersIgnoringModifiers?.lowercased() == "a"),
           selectAllInActiveTextInput(in: panel) {
            return true
        }

        if commandOnly, !textInputActive, settings.scrollDirection == .vertical,
           viewModel.searchQuery.isEmpty || viewModel.openFolder != nil,
           event.keyCode == 125 || event.keyCode == 126 {
            NotificationCenter.default.post(name: .orbitPadScrollToEnd, object: event.keyCode == 125)
            return true
        }

        if commandOnly, !textInputActive, settings.scrollDirection == .horizontal,
           viewModel.searchQuery.isEmpty || viewModel.openFolder != nil,
           event.keyCode == 123 || event.keyCode == 124 {
            let previous = (event.keyCode == 123) != settings.effectiveLanguage.isRightToLeft
            NotificationCenter.default.post(name: previous ? .orbitPadPageLeft : .orbitPadPageRight, object: nil)
            return true
        }

        if viewModel.openFolder != nil,
           !textInputActive {
            switch event.keyCode {
            case 36, 76:
                NotificationCenter.default.post(name: .orbitPadActivateFolderSelection, object: nil)
                return true
            case 48:
                return true
            case 123, 124, 125, 126:
                NotificationCenter.default.post(
                    name: .orbitPadMoveFolderSelection,
                    object: Int(event.keyCode)
                )
                return true
            default:
                break
            }
        }

        if event.keyCode == 48,
           viewModel.searchQuery.isEmpty,
           viewModel.openFolder == nil,
           event.modifierFlags.intersection([.command, .option, .control]).isEmpty {
            NotificationCenter.default.post(
                name: textInputActive ? .orbitPadBlurSearch : .orbitPadFocusSearch,
                object: nil
            )
            return true
        }

        if textInputActive, event.modifierFlags.contains(.command) {
            return false
        }

        switch event.keyCode {
        case 53:
            NotificationCenter.default.post(name: .orbitPadEscape, object: nil)
            return true

        case 36, 76:
            if viewModel.openFolder == nil,
               !viewModel.searchQuery.isEmpty {
                guard !viewModel.searchResults.isEmpty else { return true }
                NotificationCenter.default.post(name: .orbitPadActivateSelection, object: nil)
                return true
            }
            guard !textInputActive else { return false }
            guard viewModel.selection != nil else { return true }
            NotificationCenter.default.post(name: .orbitPadActivateSelection, object: nil)
            return true

        case 123...126:
            guard viewModel.openFolder == nil,
                  let direction = OrbitPadViewModel.MoveDirection(
                    keyCode: Int(event.keyCode), rightToLeft: settings.effectiveLanguage.isRightToLeft
                  ) else { return false }
            if textInputActive {
                // Leave caret movement, word selection and editing shortcuts to AppKit.
                guard event.modifierFlags.intersection([.command, .control, .shift, .option]).isEmpty,
                      !viewModel.searchQuery.isEmpty,
                      direction == .up || direction == .down || viewModel.selection != nil
                else { return false }
            }
            viewModel.moveSelection(direction: direction, continuous: settings.scrollDirection == .vertical)
            return true

        default:
            // Give the original key event to AppKit's field editor. Appending
            // event.characters by hand would bypass input methods and dead keys.
            if !textInputActive, viewModel.openFolder == nil, !viewModel.isEditing,
               Self.startsSearch(event) {
                panel.focusSearchForTyping()
            }
            return false
        }
    }

    static func startsSearch(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown,
              event.modifierFlags.intersection([.command, .control, .option, .function]).isEmpty,
              let characters = event.charactersIgnoringModifiers else { return false }
        return characters.unicodeScalars.contains {
            !CharacterSet.whitespacesAndNewlines.contains($0) &&
            !CharacterSet.controlCharacters.contains($0) &&
            !(0xF700...0xF8FF).contains($0.value)
        }
    }

    private func isTextInputActive(in window: NSWindow?) -> Bool {
        guard let responder = window?.firstResponder else { return false }
        if responder is NSTextView || responder is NSTextField { return true }
        return String(describing: type(of: responder)).contains("FieldEditor")
    }

    private func selectAllInActiveTextInput(in window: NSWindow?) -> Bool {
        if let editor = window?.firstResponder as? NSTextView, editor.isFieldEditor {
            editor.selectAll(nil)
            return true
        }
        if let field = window?.firstResponder as? NSTextField,
           let editor = field.currentEditor() {
            editor.selectAll(nil)
            return true
        }
        return NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)
    }
}
