import SwiftUI

/// Both the lightweight moving pages and the interactive grid use the
/// same badge priority. Changes in the store update visible previews, too.
struct GridIconBadge: View {
    let item: GridItem
    let isNew: Bool

    var body: some View {
        if isNew { NewAppBadge() }
        else if let app = item.app { DockBadgeView(app: app) }
    }
}

/// This overlay owns no layout or hit area. The upper corner is reserved
/// for the new-app and removal controls whenever those are present.
struct DockBadgeView: View {
    let app: AppItem
    var compact = false
    private let status = DockBadgeStore.shared

    var body: some View {
        if let badge = status.badges[app.bundleURL.path] {
            Text(badge)
                .font(.system(size: compact ? 9 : 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, compact ? 3 : 5)
                .frame(minWidth: compact ? 14 : 20, minHeight: compact ? 14 : 20)
                .background(Color(red: 0.93, green: 0.14, blue: 0.18), in: Capsule())
                .fixedSize()
                .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

struct DockBadgeSettings: View {
    @ObservedObject var settings: AppSettings
    private let status = DockBadgeStore.shared

    var body: some View {
        SettingsRow(text: settings.text(.showDockBadges), symbol: "app.badge", tint: .red,
                    detail: settings.text(.dockBadgeHint)) {
            Toggle(settings.text(.showDockBadges), isOn: $settings.showDockBadges)
                .toggleStyle(.switch).labelsHidden()
                .accessibilityIdentifier("settings.showDockBadges")
        }
        .onAppear { status.checkPermission() }
        .onChange(of: settings.showDockBadges) { _, enabled in
            if enabled { DispatchQueue.main.async { status.checkPermission() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            status.checkPermission()
        }

        if settings.showDockBadges {
            if status.badgeStatus == .permissionRequired {
                SettingsSystemLink(title: settings.text(.badgePermission)) {
                    status.checkPermission(prompt: true)
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .padding(.leading, 52).padding(.trailing, 16).padding(.bottom, 14)
            } else if status.badgeStatus == .unavailable {
                SettingsNotice(settings.text(.badgeUnavailable))
            }
        }
    }
}
