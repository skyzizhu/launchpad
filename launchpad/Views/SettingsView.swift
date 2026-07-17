//
//  SettingsView.swift
//  OrbitPad
//
//  Preferences window content.
//

import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header

            Form {
                Section {
                    Picker(settings.text(.theme), selection: $settings.theme) {
                        ForEach(AppSettings.Theme.allCases) { theme in
                            Label(settings.title(for: theme), systemImage: theme.systemImage)
                                .tag(theme)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker(settings.text(.language), selection: $settings.language) {
                        ForEach(AppSettings.Language.allCases) { language in
                            Text(settings.title(for: language)).tag(language)
                        }
                    }
                    .pickerStyle(.menu)

                    Toggle(settings.text(.launchAtLogin), isOn: $settings.launchAtLogin)
                }

                Section(settings.text(.keyboardAndTrackpad)) {
                    Picker(settings.text(.hotkey), selection: $settings.hotkeyPreset) {
                        ForEach(AppSettings.HotkeyPreset.allCases) { preset in
                            Text(settings.title(for: preset)).tag(preset)
                        }
                    }

                    shortcutPermissionRows

                    Picker(settings.text(.trackpadGesture), selection: $settings.trackpadGesture) {
                        ForEach(TrackpadGesturePreset.allCases) { gesture in
                            Text(settings.title(for: gesture)).tag(gesture)
                        }
                    }

                    if settings.trackpadGesture != .disabled {
                        Label(
                            settings.trackpadStatusText,
                            systemImage: settings.trackpadServiceStatus == .running
                                ? "checkmark.circle.fill"
                                : "exclamationmark.triangle.fill"
                        )
                        .foregroundStyle(
                            settings.trackpadServiceStatus == .running ? .green : .orange
                        )

                        Text(settings.text(.trackpadPrivateAPIHint))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)

                        Text(settings.text(.gestureConflictHint))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)

                        Button(settings.text(.openTrackpadSettings)) {
                            settings.openTrackpadSettings()
                        }
                    }
                }
            }
            .formStyle(.grouped)
        }
        .padding(28)
        .frame(width: 520, height: 570)
        .environment(\.layoutDirection, settings.layoutDirection)
        .environment(\.locale, settings.locale)
        .preferredColorScheme(settings.colorScheme)
        .onAppear {
            settings.refreshGlobalShortcutPermissions(rebuildEventTap: true)
        }
    }

    @ViewBuilder
    private var shortcutPermissionRows: some View {
        permissionRow(
            title: settings.text(.inputMonitoring),
            state: settings.inputMonitoringPermission,
            request: settings.requestInputMonitoringPermission,
            openSettings: settings.openInputMonitoringSettings
        )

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
                Label(
                    settings.text(state == .granted ? .permissionGranted : .permissionRequired),
                    systemImage: state == .granted
                        ? "checkmark.circle.fill"
                        : "exclamationmark.triangle.fill"
                )
                .foregroundStyle(state == .granted ? .green : .orange)

                if state == .required {
                    Button(settings.text(.grantPermission), action: request)
                    Button(action: openSettings) {
                        Image(systemName: "gear")
                    }
                    .help(title)
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(settings.text(.settings))
                .font(.system(size: 24, weight: .semibold))

            Text(settings.text(.settingsSubtitle))
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }
}
