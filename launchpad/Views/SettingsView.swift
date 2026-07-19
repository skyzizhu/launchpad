//
//  SettingsView.swift
//  OrbitPad
//
//  Native, sectioned preferences window.
//

import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    let actions: SettingsActions

    @State private var selectedPane: Pane = .general
    @State private var isPerformingAction = false
    @State private var feedback: ActionFeedback?
    @State private var showsResetConfirmation = false

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            detail
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 760, idealWidth: 800, minHeight: 560, idealHeight: 600)
        .environment(\.layoutDirection, settings.layoutDirection)
        .environment(\.locale, settings.locale)
        .preferredColorScheme(settings.colorScheme)
        .confirmationDialog(
            settings.text(.resetLayoutTitle),
            isPresented: $showsResetConfirmation,
            titleVisibility: .visible
        ) {
            Button(settings.text(.resetLayout), role: .destructive) {
                perform(actions.resetLayout)
            }
            Button(settings.text(.cancel), role: .cancel) {}
        } message: {
            Text(settings.text(.resetLayoutMessage))
        }
        .onAppear {
            settings.refreshLaunchAtLoginStatus()
            settings.refreshGlobalShortcutPermissions(rebuildEventTap: true)
            settings.refreshTrackpadServiceIfNeeded()
        }
        .onDisappear {
            settings.setShortcutRecording(false)
        }
    }

    private var sidebar: some View {
        List(Pane.allCases, selection: $selectedPane) { pane in
            Label(settings.text(pane.titleKey), systemImage: pane.systemImage)
                .tag(pane)
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 176, ideal: 190, max: 220)
        .safeAreaInset(edge: .top) {
            HStack(spacing: 10) {
                applicationIcon
                    .frame(width: 28, height: 28)
                Text("LaunchSpace")
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
    }

    private var detail: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(settings.text(selectedPane.titleKey))
                .font(.system(size: 24, weight: .semibold))
                .padding(.horizontal, 28)
                .padding(.top, 24)
                .padding(.bottom, 12)

            Group {
                switch selectedPane {
                case .general:
                    generalPane
                case .shortcuts:
                    shortcutsPane
                case .layout:
                    layoutPane
                case .about:
                    aboutPane
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var generalPane: some View {
        settingsForm {
            Section {
                Picker(settings.text(.theme), selection: deferredThemeSelection) {
                    ForEach(AppSettings.Theme.allCases) { theme in
                        Label(settings.title(for: theme), systemImage: theme.systemImage)
                            .tag(theme)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section {
                Picker(settings.text(.language), selection: $settings.language) {
                    ForEach(AppSettings.Language.allCases) { language in
                        Text(settings.title(for: language)).tag(language)
                    }
                }
                .pickerStyle(.menu)

                Toggle(settings.text(.launchAtLogin), isOn: $settings.launchAtLogin)

                Toggle(settings.text(.showMenuBarIcon), isOn: $settings.showMenuBarIcon)

                if settings.launchAtLogin {
                    launchAtLoginStatusRow
                }
            }
        }
    }

    private var deferredThemeSelection: Binding<AppSettings.Theme> {
        Binding(
            get: { settings.theme },
            set: { nextTheme in
                guard nextTheme != settings.theme else { return }
                DispatchQueue.main.async { [settings] in
                    guard nextTheme != settings.theme else { return }
                    settings.theme = nextTheme
                }
            }
        )
    }

    private var shortcutsPane: some View {
        settingsForm {
            Section(settings.text(.hotkey)) {
                Picker(settings.text(.hotkey), selection: $settings.hotkeyPreset) {
                    ForEach(AppSettings.HotkeyPreset.allCases) { preset in
                        Text(settings.title(for: preset)).tag(preset)
                    }
                }

                if settings.hotkeyPreset == .custom {
                    LabeledContent(settings.text(.hotkeyCustom)) {
                        ShortcutRecorderView(
                            hotkey: settings.customHotkey,
                            idleTitle: settings.text(.recordShortcut),
                            recordingTitle: settings.text(.recordingShortcut),
                            onChange: settings.setRecordedHotkey,
                            onRecordingChanged: settings.setShortcutRecording
                        )
                        .frame(height: 24)
                    }

                    Text(settings.text(.shortcutRequirement))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                if settings.shortcutHasLikelyConflict {
                    Label(settings.text(.shortcutConflictWarning), systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                }

                if settings.hotkeyPreset == .commandF4 {
                    shortcutCaptureStatus
                }
            }

            Section(settings.text(.keyboardAndTrackpad)) {
                LabeledContent(settings.text(.pageNavigationShortcut)) {
                    Text("⌘←  ⌘→")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                if settings.activeHotkey != nil {
                    shortcutPermissionRows
                }

                Picker(settings.text(.trackpadGesture), selection: $settings.trackpadGesture) {
                    ForEach(TrackpadGesturePreset.allCases) { gesture in
                        Text(settings.title(for: gesture)).tag(gesture)
                    }
                }

                if settings.trackpadGesture != .disabled {
                    Text(settings.trackpadGestureDescription)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    if settings.hasSystemAppsGestureConflict {
                        systemAppsGestureConflict
                    }

                    if settings.trackpadServiceStatus != .running {
                        Label(
                            settings.trackpadStatusText,
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .foregroundStyle(.orange)
                    }

                    Text(settings.text(.trackpadPrivateAPIHint))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    if !settings.hasSystemAppsGestureConflict {
                        Text(settings.text(.gestureConflictHint))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }

                    Button(settings.text(.openTrackpadSettings)) {
                        settings.openTrackpadSettings()
                    }
                }
            }
        }
    }

    private var systemAppsGestureConflict: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(
                settings.text(.systemAppsGestureConflictTitle),
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.orange)

            Text(settings.text(.systemAppsGestureConflictMessage))
                .font(.system(size: 11))
                .foregroundStyle(.primary)

        }
        .padding(10)
        .background(Color.orange.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(Color.orange.opacity(0.28), lineWidth: 1)
        }
    }

    private var layoutPane: some View {
        settingsForm {
            Section {
                LabeledContent(settings.text(.layoutFixedGrid)) {
                    Text("7 × 5")
                        .foregroundStyle(.secondary)
                }

                Button {
                    perform(actions.refreshApplications)
                } label: {
                    Label(settings.text(.refreshApplications), systemImage: "arrow.clockwise")
                }
                .disabled(isPerformingAction)

                Button {
                    showsResetConfirmation = true
                } label: {
                    Label(settings.text(.resetLayout), systemImage: "arrow.counterclockwise")
                }
                .disabled(isPerformingAction)
            }

            Section(settings.text(.dataLocation)) {
                Button {
                    perform(actions.revealLayoutFile)
                } label: {
                    Label(settings.text(.revealLayoutFile), systemImage: "folder")
                }

                HStack(spacing: 10) {
                    Button {
                        perform(actions.exportLayout)
                    } label: {
                        Label(settings.text(.exportLayout), systemImage: "square.and.arrow.up")
                    }

                    Button {
                        perform(actions.importLayout)
                    } label: {
                        Label(settings.text(.importLayout), systemImage: "square.and.arrow.down")
                    }
                }
                .disabled(isPerformingAction)
            }

            if isPerformingAction {
                Section {
                    ProgressView()
                        .controlSize(.small)
                }
            } else if let feedback, feedback.isError {
                Section {
                    Label(feedback.message, systemImage: feedback.systemImage)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private var aboutPane: some View {
        settingsForm {
            Section {
                HStack(spacing: 16) {
                    applicationIcon
                        .frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("LaunchSpace")
                            .font(.system(size: 20, weight: .semibold))
                        Text("\(settings.text(.applicationVersion)) \(appVersion)")
                            .foregroundStyle(.secondary)
                    }
                }

                LabeledContent(settings.text(.dataLocation)) {
                    Text("~/Library/Application Support/LaunchSpace/layout.json")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private var applicationIcon: some View {
        Image(nsImage: NSApp.applicationIconImage ?? NSImage())
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .accessibilityHidden(true)
    }

    private func settingsForm<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        Form(content: content)
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 12)
    }

    @ViewBuilder
    private var launchAtLoginStatusRow: some View {
        switch settings.launchAtLoginState {
        case .enabled:
            EmptyView()
        case .requiresApproval:
            LabeledContent {
                Button(settings.text(.openLoginItemsSettings)) {
                    settings.openLoginItemsSettings()
                }
            } label: {
                Label(settings.text(.launchAtLoginRequiresApproval), systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }
        case .unavailable:
            VStack(alignment: .leading, spacing: 4) {
                Label(settings.text(.launchAtLoginUnavailable), systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)

                if let error = settings.launchAtLoginError {
                    Text(error)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        case .disabled:
            EmptyView()
        }
    }

    @ViewBuilder
    private var shortcutCaptureStatus: some View {
        if !settings.shortcutOverrideReady {
            Label(
                settings.text(.shortcutOverrideNeedsPermission),
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(.system(size: 11))
            .foregroundStyle(.orange)
        }
    }

    @ViewBuilder
    private var shortcutPermissionRows: some View {
        permissionRow(
            title: settings.text(.accessibility),
            state: settings.accessibilityPermission,
            request: settings.requestAccessibilityPermission,
            openSettings: settings.openAccessibilitySettings
        )

        Button(settings.text(.openKeyboardSettings)) {
            settings.openKeyboardSettings()
        }
    }

    private func permissionRow(
        title: String,
        state: HotkeyService.PermissionState,
        request: @escaping () -> Void,
        openSettings: @escaping () -> Void
    ) -> some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                if state == .required {
                    Label(
                        settings.text(.permissionRequired),
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(.orange)

                    Button(settings.text(.grantPermission), action: request)
                    Button(action: openSettings) {
                        Image(systemName: "gear")
                    }
                    .help(title)
                }
            }
        }
    }

    private func perform(_ action: @escaping SettingsActions.Action) {
        guard !isPerformingAction else { return }
        feedback = nil
        isPerformingAction = true

        Task { @MainActor in
            defer { isPerformingAction = false }
            do {
                if try await action() {
                    feedback = .success(settings.text(.operationComplete))
                }
            } catch {
                feedback = .failure(error.localizedDescription)
            }
        }
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return [version, build.map { "(\($0))" }]
            .compactMap { $0 }
            .joined(separator: " ")
    }
}

private extension SettingsView {
    enum Pane: String, CaseIterable, Identifiable {
        case general
        case shortcuts
        case layout
        case about

        var id: String { rawValue }

        var titleKey: AppSettings.TextKey {
            switch self {
            case .general: return .general
            case .shortcuts: return .shortcuts
            case .layout: return .layout
            case .about: return .about
            }
        }

        var systemImage: String {
            switch self {
            case .general: return "gearshape"
            case .shortcuts: return "keyboard"
            case .layout: return "square.grid.3x3"
            case .about: return "info.circle"
            }
        }
    }

    struct ActionFeedback {
        let message: String
        let isError: Bool

        var systemImage: String {
            isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
        }

        static func success(_ message: String) -> ActionFeedback {
            ActionFeedback(message: message, isError: false)
        }

        static func failure(_ message: String) -> ActionFeedback {
            ActionFeedback(message: message, isError: true)
        }
    }
}
