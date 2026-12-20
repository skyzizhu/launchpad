import Foundation
import Observation

@MainActor @Observable
final class DockShortcutStore {
    static let shared = DockShortcutStore()
    private(set) var status: DockShortcutStatus?
    private(set) var busy = false
    @ObservationIgnored private var request: NSXPCConnection?
    @ObservationIgnored private var timeout: Task<Void, Never>?
    @ObservationIgnored private var generation = 0

    /// Claim before writing. Even if a reply is lost, a later launch must
    /// not undo a user's decision to remove the shortcut.
    static func claimAutomaticPin(background: Bool, app: URL, defaults: UserDefaults) -> Bool {
        let key = "LaunchSpace.dmg.didOfferDockShortcut"
        guard background, !defaults.bool(forKey: key), DockShortcut.isInstalled(app) else { return false }
        defaults.set(true, forKey: key)
        return true
    }

    func pinOnceIfNeeded(background: Bool) {
        guard Self.claimAutomaticPin(background: background, app: Bundle.main.bundleURL, defaults: .standard)
        else { return }
        perform(.add)
    }

    func perform(_ action: DockShortcutAction) {
        guard !busy else { return }
        if action == .check && request != nil { return }
        cancel()
        busy = action != .check
        let connection = LauncherHelperConnection.connection()
        let token = generation
        request = connection
        let finish: @Sendable (Int) -> Void = { [weak self] raw in
            Task { @MainActor [weak self] in
                guard let self, generation == token else { return }
                cancel()
                status = DockShortcutStatus(rawValue: raw) ?? .unavailable
            }
        }
        timeout = Task {
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            finish(DockShortcutStatus.unavailable.rawValue)
        }
        connection.resume()
        let proxy = connection.remoteObjectProxyWithErrorHandler { _ in
            finish(DockShortcutStatus.unavailable.rawValue)
        } as? LauncherHelperProtocol
        proxy?.shortcut(action: action.rawValue, reply: finish)
    }

    private func cancel() {
        generation &+= 1
        timeout?.cancel()
        timeout = nil
        request?.invalidate()
        request = nil
        busy = false
    }
}
