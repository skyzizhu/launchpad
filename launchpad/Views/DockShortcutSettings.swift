import Combine
import SwiftUI

extension DockShortcutStatus {
    // A saved preference alone doesn't guarantee a visible Dock icon.
    var showsFinderShortcut: Bool { self != .pinned }
}

struct DockShortcutSettings: View {
    @ObservedObject var settings: AppSettings
    @Environment(\.appearsActive) private var active
    @State private var rowVisible = false
    var store = DockShortcutStore.shared

    private enum Monitoring { case paused, confirming, watching }

    private var monitoring: Monitoring {
        // The Finder shortcut reflects Dock membership even with background mode off.
        guard rowVisible, store.settingsWindowVisible else { return .paused }
        return store.status == .saved ? .confirming : .watching
    }

    @ViewBuilder private var backgroundAccessory: some View {
        if let status = store.status, !store.busy {
            if status.showsFinderShortcut {
                SettingsSystemLink(title: settings.text(.showInFinder), showsBackground: true) {
                    LauncherService.showInFinder(Bundle.main.bundleURL)
                }
                .accessibilityIdentifier("settings.showInFinder")
            } else {
                SettingsStatus(text: settings.text(.addedToDock), kind: .complete, identifier: "settings.dockPinned")
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            backgroundMode
            if settings.runInBackground { shortcutControls }
        }
        .onScrollVisibilityChange(threshold: 0.01) { rowVisible = $0 }
        .task(id: monitoring) {
            guard monitoring != .paused else { return }
            await store.monitorStatus()
        }
        .onReceive(DistributedNotificationCenter.default().publisher(for: .init("com.apple.dock.prefchanged"))
            .receive(on: RunLoop.main)) { _ in
            if monitoring != .paused { store.refreshStatus() }
        }
        .onChange(of: active) { _, active in
            if active && monitoring != .paused { store.refreshStatus() }
        }
    }

    private var backgroundMode: some View {
        SettingsRow(text: settings.text(.backgroundMode), symbol: "macwindow", tint: .indigo,
                    detail: settings.text(.backgroundModeHint), accessory: { backgroundAccessory }) {
            Toggle(settings.text(.backgroundMode), isOn: $settings.runInBackground)
                .toggleStyle(.switch).labelsHidden()
                .accessibilityIdentifier("settings.runInBackground")
                .accessibilityHint(settings.text(.backgroundModeHint))
        }
    }

    private var shortcutControls: some View {
        Group {
            if store.busy || store.status == nil {
                ProgressView().controlSize(.small)
                    .padding(.leading, 52).padding(.bottom, 14)
            } else {
                shortcutActions
            }
        }
        .font(.callout)
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
    }

    @ViewBuilder private var shortcutActions: some View {
        switch store.status {
        case .saved:
            Label(settings.text(.dockManualHint), systemImage: "info.circle")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 52).padding(.trailing, 16).padding(.bottom, 14)
        case .available:
            Button(settings.text(.addToDock)) { store.perform(.add) }
                .accessibilityIdentifier("settings.addToDock")
                .padding(.leading, 52).padding(.bottom, 14)
        case .otherCopy:
            SettingsNotice(settings.text(.otherDockCopy)) {
                Button(settings.text(.replaceDockCopy)) { store.perform(.replaceOtherCopy) }
                    .accessibilityIdentifier("settings.replaceDockCopy")
            }
        case .needsInstall, .unavailable:
            SettingsNotice(settings.text(store.status == .needsInstall ? .dockInstallHint : .dockManualHint))
        case .pinned, nil:
            EmptyView()
        }
    }
}
