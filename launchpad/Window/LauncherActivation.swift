import AppKit

@MainActor
enum LauncherActivation {
    /// In background mode the prebuilt nonactivating panel only borrows
    /// keyboard focus. Settings is a normal window and needs app activation.
    static func policy(background: Bool, settingsOpen: Bool) -> NSApplication.ActivationPolicy {
        guard background else { return .regular }
        return settingsOpen ? .accessory : .prohibited
    }

    static func bringSettingsForward(_ window: NSWindow) {
        if NSApp.isHidden { NSApp.unhide(nil) }
        if window.isMiniaturized { window.deminiaturize(nil) }
        // A nonactivating panel can set NSApp.isActive without making us the
        // foreground process. Only explicitly opening Settings should do so.
        if !NSRunningApplication.current.isActive {
            NSApp.activate(ignoringOtherApps: true)
        }
        window.makeKeyAndOrderFront(nil)
        window.makeMain()
    }
}
