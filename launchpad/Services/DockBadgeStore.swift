import Foundation
import Observation

/// Keep Dock badges out of the catalog, usage history and saved layout.
/// All visibility changes and preference updates are serialized on the main actor.
@MainActor @Observable
final class DockBadgeStore {
    static let shared = DockBadgeStore()
    private(set) var badges = [String: String]()
    private(set) var badgeStatus: DockBadgeStatus?
    @ObservationIgnored private var refresh: Task<Void, Never>?
    @ObservationIgnored private var request: NSXPCConnection?
    @ObservationIgnored private var requestID: UInt = 0
    @ObservationIgnored private var timeout: Task<Void, Never>?
    @ObservationIgnored private var visible = false
    @ObservationIgnored private var showsBadges = false

    func setEnabled(_ enabled: Bool) {
        guard showsBadges != enabled else { return }
        showsBadges = enabled
        updateMonitoring()
    }

    func setVisible(_ value: Bool) {
        guard visible != value else { return }
        visible = value
        updateMonitoring()
    }

    private func updateMonitoring() {
        stopRequest()
        if !visible || !showsBadges {
            if !badges.isEmpty { badges = [:] }
            if !showsBadges { badgeStatus = nil }
        } else {
            readBadges()
        }
    }

    func checkPermission(prompt: Bool = false) {
        guard showsBadges, !visible else { return }
        readBadges(prompt: prompt)
    }

    private func stopRequest() {
        refresh?.cancel()
        refresh = nil
        timeout?.cancel()
        timeout = nil
        requestID &+= 1
        request?.invalidate()
        request = nil
    }

    private func readBadges(prompt: Bool = false) {
        guard showsBadges, request == nil else { return }
        let connection = LauncherHelperConnection.connection()
        request = connection
        connection.resume()
        let token = requestID
        let finish: @Sendable ([String: String], Int) -> Void = { [weak self] labels, raw in
            Task { @MainActor [weak self] in
                guard let self, self.requestID == token else { return }
                self.finishRead(labels, status: DockBadgeStatus(rawValue: raw) ?? .unavailable)
            }
        }
        timeout = Task {
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            finish([:], DockBadgeStatus.unavailable.rawValue)
        }
        let proxy = connection.remoteObjectProxyWithErrorHandler { _ in
            finish([:], DockBadgeStatus.unavailable.rawValue)
        } as? LauncherHelperProtocol
        proxy?.read(prompt: prompt, includeLabels: visible, reply: finish)
    }

    private func finishRead(_ labels: [String: String], status: DockBadgeStatus) {
        stopRequest()
        if status != badgeStatus { badgeStatus = status }
        if badges != labels { badges = labels }
        guard visible, showsBadges, status == .ready else { return }
        refresh = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            self?.readBadges()
        }
    }
}
