import SwiftUI

/// The global shortcut is editable. Navigation shortcuts only drive the sample
/// while Settings is key and never change the user's actual page or scroll offset.
struct ShortcutSettings: View {
    @ObservedObject var settings: AppSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var recording = false
    @State private var showingGestureInfo = false

    var body: some View {
        VStack(spacing: 16) {
            SettingsGroup {
                HStack(spacing: 10) {
                    heading(.toggleLauncher, symbol: "keyboard.fill", tint: .purple)
                    Spacer(minLength: 0)
                    recorder
                    if !recording, settings.activeHotkey != .commandF4 {
                        Button {
                            settings.setRecordedHotkey(.commandF4)
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .frame(width: 26, height: 30)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(settings.text(.restoreShortcut))
                        .accessibilityLabel(settings.text(.restoreShortcut))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                if recording {
                    caption(settings.text(.shortcutRequirement))
                } else if settings.shortcutRejected || registrationFailed {
                    warning(settings.text(.shortcutRegistrationUnavailable))
                } else if settings.shortcutHasLikelyConflict {
                    warning(settings.text(.shortcutConflictWarning))
                }
            }

            SettingsGroup {
                heading(settings.scrollDirection == .vertical ? .scrollToEnds : .pageNavigationShortcut,
                        symbol: settings.scrollDirection == .vertical ? "arrow.up.arrow.down" : "arrow.left.arrow.right",
                        tint: .blue)
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                NavigationPreview(settings: settings)
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
                    .padding(.bottom, 16)
            }

            SettingsGroup {
                HStack(spacing: 8) {
                    heading(.trackpadGesture, symbol: "hand.pinch.fill", tint: .indigo)
                    Spacer()
                    if settings.trackpadGesture != .disabled, !settings.hasSystemAppsGestureConflict,
                       settings.trackpadServiceStatus == .running || settings.trackpadServiceStatus == .receiving {
                        let active = settings.trackpadServiceStatus == .receiving
                        HStack(spacing: 5) {
                            Circle().fill(active ? Color.green : .secondary).frame(width: 7, height: 7)
                            Text(settings.trackpadStatusText)
                                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityElement(children: .combine)
                    }
                    Button { showingGestureInfo.toggle() } label: {
                        Image(systemName: "info.circle")
                            .font(.system(size: 15))
                            .foregroundStyle(.secondary)
                            .frame(width: 25, height: 25)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(settings.text(.trackpadPrivateAPIHint))
                    .popover(isPresented: $showingGestureInfo) {
                        Text(settings.text(.trackpadPrivateAPIHint))
                            .frame(width: 248, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(16)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                HStack(alignment: .top, spacing: 12) {
                    ForEach(TrackpadGesturePreset.allCases) { preset in
                        let selected = settings.trackpadGesture == preset
                        SettingsPreviewChoice(title: settings.title(for: preset), selected: selected) {
                            if !selected || preset != .disabled { settings.trackpadGesture = preset }
                        } preview: { hovered in
                            TrackpadIllustration(preset: preset, selected: selected, hovered: hovered)
                        }
                        .accessibilityIdentifier("settings.gesture." + preset.rawValue)
                    }
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 12)
                if settings.trackpadGesture != .disabled {
                    caption(settings.text(.trackpadPinchBehavior))
                    if settings.hasSystemAppsGestureConflict {
                        warning(settings.text(.systemAppsGestureConflictMessage))
                        Button(settings.text(.openTrackpadSettings), action: settings.openTrackpadSettings)
                            .buttonStyle(.link)
                            .padding(.bottom, 14)
                    } else if settings.trackpadServiceStatus == .unavailable || settings.trackpadServiceStatus == .failed {
                        warning(settings.trackpadStatusText)
                    }
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: settings.trackpadGesture)

            SettingsGroup {
                SettingsRow(text: settings.text(.hotCorner), symbol: "macwindow", tint: .teal) {
                    Picker(settings.text(.hotCorner), selection: $settings.hotCorner) {
                        ForEach(LauncherCorner.allCases, id: \.self) { corner in
                            Text(settings.text(corner.title)).tag(corner)
                        }
                    }
                    .fixedSize().labelsHidden()
                    .accessibilityIdentifier("settings.hotCorner")
                }
                if settings.hotCorner != .disabled { caption(settings.text(.hotCornerHint)) }
            }
        }
    }

    private var registrationFailed: Bool {
        if case .unavailable = settings.shortcutRegistrationState { return settings.activeHotkey != nil }
        return false
    }

    private var recorder: some View {
        ShortcutRecorderView(
            hotkey: settings.activeHotkey, language: settings.effectiveLanguage,
            idleTitle: settings.text(.recordShortcut), recordingTitle: settings.text(.recordingShortcut),
            onChange: settings.setRecordedHotkey,
            onRecordingChanged: { active in
                settings.setShortcutRecording(active)
                // Dismantling a recorder can also end a session during a view update.
                DispatchQueue.main.async { recording = active }
            }
        )
        .frame(minWidth: 100, maxWidth: 224, minHeight: 34, maxHeight: 34)
        .background(Color.accentColor.opacity(recording ? 0.13 : 0.075), in: .rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.accentColor.opacity(recording ? 0.9 : 0.26), lineWidth: recording ? 2 : 1)
                .allowsHitTesting(false)
        }
        .help(settings.text(recording ? .shortcutRequirement : .recordShortcut))
    }

    private func heading(_ key: AppSettings.TextKey, symbol: String, tint: Color) -> some View {
        HStack(spacing: 10) {
            SettingsSymbol(name: symbol, tint: tint)
            Text(settings.text(key))
                .font(.system(size: 14, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.orange.opacity(0.12), in: .rect(cornerRadius: 10))
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
    }
}

private struct NavigationPreview: View {
    @ObservedObject var settings: AppSettings
    @State private var position = 1
    @State private var lastStep = 0
    @State private var hoveredStep = 0
    private var vertical: Bool { settings.scrollDirection == .vertical }

    var body: some View {
        HStack(spacing: 8) {
            keyPair(-1)
            ScrollDirectionThumbnail(direction: settings.scrollDirection, size: settings.iconSize,
                                     hovered: false, previewPosition: position)
                .overlay {
                    GeometryReader { proxy in
                        Color.clear.contentShape(Rectangle())
                            .onTapGesture { point in
                                let before = vertical ? point.y < proxy.size.height / 2 : point.x < proxy.size.width / 2
                                navigate(before ? -1 : 1)
                            }
                    }
                }
                .frame(maxWidth: 214)
                .frame(height: 104)
                .accessibilityHidden(true)
            keyPair(1)
        }
        .environment(\.layoutDirection, .leftToRight)
        .onChange(of: settings.scrollDirection) { _, _ in
            position = 1
            lastStep = 0
        }
    }

    private func navigate(_ step: Int) {
        lastStep = step
        position = vertical ? (step < 0 ? 0 : 2) : min(2, max(0, position + step))
    }

    private func keyPair(_ step: Int) -> some View {
        let previous = step < 0
        let key: KeyEquivalent = vertical ? (previous ? .upArrow : .downArrow) : (previous ? .leftArrow : .rightArrow)
        let arrow = vertical ? (previous ? "↑" : "↓") : (previous ? "←" : "→")
        let label = settings.text(vertical ? (previous ? .jumpToTop : .jumpToBottom) :
                                    ((previous != settings.effectiveLanguage.isRightToLeft) ? .previousPage : .nextPage))
        return Button {
            navigate(step)
        } label: {
            VStack(spacing: 9) {
                HStack(spacing: 4) {
                    SettingsKeycap(label: "⌘")
                    SettingsKeycap(label: arrow)
                }
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(lastStep == step ? Color.accentColor : .primary)
            .frame(minWidth: 72, maxWidth: .infinity, minHeight: 72)
            .background(Color.accentColor.opacity(hoveredStep == step ? 0.065 : 0), in: .rect(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hoveredStep = step }
            else if hoveredStep == step { hoveredStep = 0 }
        }
        .keyboardShortcut(key, modifiers: .command)
        .accessibilityLabel(label)
        .accessibilityIdentifier(previous ? "settings.navigation.backward" : "settings.navigation.forward")
    }
}

private struct TrackpadIllustration: View {
    let preset: TrackpadGesturePreset
    let selected: Bool
    let hovered: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let trackpad = RoundedRectangle(cornerRadius: 7, style: .continuous)
        let active = selected && preset != .disabled
        let fingers = max(0, preset.fingerCount - 1)
        let pinch = hovered && !reduceMotion
        ZStack {
            trackpad
                .fill(.linearGradient(colors: [Color(white: dark ? 0.34 : 0.99), Color(white: dark ? 0.24 : 0.87)],
                                      startPoint: .top, endPoint: .bottom))
                .overlay { trackpad.strokeBorder(.primary.opacity(0.19), lineWidth: 0.8) }
                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
            if preset == .disabled {
                Image(systemName: "nosign")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(0...fingers, id: \.self) { index in
                    let thumb = index == 0
                    let x = thumb ? -13 : (CGFloat(index) - CGFloat(fingers + 1) / 2) * 13 + 4
                    let y: CGFloat = thumb ? 12 : (index == 1 || index == fingers ? -6 : -10)
                    Circle()
                        .fill(active || hovered ? Color.accentColor : .secondary)
                        .frame(width: thumb ? 10 : 8, height: thumb ? 10 : 8)
                        .offset(x: x * (pinch ? 0.65 : 1), y: y * (pinch ? 0.56 : 1))
                }
            }
        }
        .frame(width: 76, height: 46)
        .frame(maxWidth: .infinity, minHeight: 68)
        .background(selected ? Color.accentColor.opacity(0.10) : .primary.opacity(0.045), in: .rect(cornerRadius: 11))
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: hovered)
    }
}
