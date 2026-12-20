import SwiftUI

struct DockShortcutSettings: View {
    @ObservedObject var settings: AppSettings
    @Environment(\.appearsActive) private var active
    private let store = DockShortcutStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if store.busy || store.status == nil {
                ProgressView().controlSize(.small)
            } else if store.status == .pinned {
                Label(settings.text(.addedToDock), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityIdentifier("settings.dockPinned")
            } else if store.status == .saved {
                Label(settings.text(.dockSavedHint), systemImage: "clock")
                    .fixedSize(horizontal: false, vertical: true)
                    .task {
                        do { try await Task.sleep(for: .seconds(2)) } catch { return }
                        store.perform(.check)
                    }
            } else if store.status == .available {
                Button(settings.text(.addToDock)) { store.perform(.add) }
                    .accessibilityIdentifier("settings.addToDock")
            } else if store.status == .otherCopy {
                Text(settings.text(.otherDockCopy))
                Button(settings.text(.replaceDockCopy)) { store.perform(.replaceOtherCopy) }
                    .accessibilityIdentifier("settings.replaceDockCopy")
            } else {
                Text(settings.text(store.status == .needsInstall ? .dockInstallHint : .dockManualHint))
                Button(settings.text(.showInFinder)) {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                }
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
        .padding(.leading, 52).padding(.trailing, 16).padding(.bottom, 14)
        .onAppear { store.perform(.check) }
        .onChange(of: active) { _, active in
            if active { store.perform(.check) }
        }
    }
}
