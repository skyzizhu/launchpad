//
//  AppSettings.swift
//  OrbitPad
//
//  User-facing preferences persisted in UserDefaults.
//

import AppKit
import Combine
import Foundation
import ServiceManagement
import SwiftUI

@MainActor
final class AppSettings: ObservableObject {
    enum LaunchAtLoginState: Equatable {
        case disabled
        case enabled
        case requiresApproval
        case unavailable
    }

    enum Theme: String, CaseIterable, Identifiable {
        case system
        case light
        case dark

        var id: String { rawValue }

        var appearance: NSAppearance? {
            switch self {
            case .system: return nil
            case .light: return NSAppearance(named: .aqua)
            case .dark: return NSAppearance(named: .darkAqua)
            }
        }
    }

    enum HotkeyPreset: String, CaseIterable {
        case none
        case commandF4
        case commandBacktick
        case optionSpace
        case controlSpace
        case commandOptionSpace
        case custom

        func hotkey(customHotkey: Hotkey?) -> Hotkey? {
            switch self {
            case .none:
                return nil
            case .commandF4:
                return .commandF4
            case .commandBacktick:
                return Hotkey(keyCode: 0x32, modifiers: 0x0100)
            case .optionSpace:
                return Hotkey(keyCode: 0x31, modifiers: 0x0800)
            case .controlSpace:
                return Hotkey(keyCode: 0x31, modifiers: 0x1000)
            case .commandOptionSpace:
                return Hotkey(keyCode: 0x31, modifiers: 0x0100 | 0x0800)
            case .custom:
                return customHotkey
            }
        }

        static func persistedValue(_ value: String?) -> HotkeyPreset? {
            guard let value else { return nil }
            // Migrate the unreliable bare-F4 preset used by older builds.
            if value == "f4" { return .commandF4 }
            return HotkeyPreset(rawValue: value)
        }
    }

    private let defaults: UserDefaults
    let launcherAppearance: LauncherAppearance

    @Published var theme: Theme {
        didSet {
            defaults.set(theme.rawValue, forKey: Self.themeKey)
        }
    }

    @Published var scrollDirection: LauncherScrollDirection {
        didSet { defaults.set(scrollDirection.rawValue, forKey: Self.scrollDirectionKey) }
    }

    @Published var iconSize: LauncherIconSize {
        didSet { defaults.set(iconSize.rawValue, forKey: Self.iconSizeKey) }
    }

    @Published var language: Language {
        didSet {
            defaults.set(language.rawValue, forKey: Self.languageKey)
        }
    }

    @Published private(set) var systemLanguage: Language

    @Published private(set) var launchAtLogin = defaultLaunchAtLogin
    private(set) var shouldOfferLaunchAtLogin = false
    private var requestedLoginState: Bool?

    @Published var showMenuBarIcon: Bool {
        didSet {
            defaults.set(showMenuBarIcon, forKey: Self.showMenuBarIconKey)
        }
    }

    @Published var hotCorner: LauncherCorner {
        didSet { defaults.set(hotCorner.rawValue, forKey: Self.cornerKey) }
    }

    @Published var showDockBadges: Bool {
        didSet { defaults.set(showDockBadges, forKey: Self.badgesKey) }
    }

    @Published var runInBackground: Bool {
        didSet { defaults.set(runInBackground, forKey: Self.backgroundModeKey) }
    }

    @Published var showFrequentApps: Bool {
        didSet { defaults.set(showFrequentApps, forKey: Self.showFrequentAppsKey) }
    }

    @Published private(set) var activeHotkey: Hotkey?
    @Published private(set) var shortcutRejected = false

    @Published var trackpadGesture: TrackpadGesturePreset {
        didSet {
            defaults.set(trackpadGesture.rawValue, forKey: Self.trackpadGestureKey)
            // Raw contact callbacks cannot consume macOS's system gesture. Stop
            // listening until the matching Apps gesture is disabled so one
            // pinch can never present both launchers.
            TrackpadGestureService.shared.update(.disabled)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.refreshSystemTrackpadGestureConflict()
                TrackpadGestureService.shared.update(self.effectiveTrackpadGesture)
            }
        }
    }

    @Published private(set) var shortcutRegistrationState: HotkeyService.RegistrationState = .inactive
    @Published private(set) var trackpadServiceStatus: TrackpadGestureService.Status = .disabled
    @Published private(set) var systemAppsPinchGestureEnabled = false
    @Published private(set) var launchAtLoginState: LaunchAtLoginState = .disabled
    @Published private(set) var launchAtLoginError: String?

    private static let scrollDirectionKey = "OrbitPad.settings.scrollDirection"
    private static let iconSizeKey = "OrbitPad.settings.iconSize"
    private static let themeKey = "OrbitPad.settings.theme"
    nonisolated private static let languageKey = "OrbitPad.settings.language"

    nonisolated static var storedLanguage: Language {
        Language.persistedValue(UserDefaults.standard.string(forKey: languageKey)) ?? defaultLanguage
    }
    private static let launchAtLoginKey = "OrbitPad.settings.launchAtLogin"
    private static let launchAtLoginDefaultMigrationKey = "OrbitPad.settings.launchAtLoginDefault.v2"
    private static let showMenuBarIconKey = "OrbitPad.settings.showMenuBarIcon"
    private static let cornerKey = "LaunchSpace.dmg.hotCorner"
    private static let badgesKey = "LaunchSpace.dmg.showDockBadges"
    private static let backgroundModeKey = "LaunchSpace.dmg.runInBackground"
    private static let showFrequentAppsKey = "OrbitPad.settings.showFrequentApps"
    private static let hotkeyKey = "OrbitPad.settings.hotkey"
    private static let customHotkeyKey = "OrbitPad.settings.customHotkey"
    private static let trackpadGestureKey = "OrbitPad.settings.trackpadGesture"
    nonisolated static let defaultLanguage: Language = .system
    static let defaultLaunchAtLogin = false
    static let defaultShowMenuBarIcon = true
    static let defaultHotkeyPreset: HotkeyPreset = .commandF4
    static let defaultTrackpadGesture: TrackpadGesturePreset = .fourFingerPinch
    private var cancellables = Set<AnyCancellable>()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        launcherAppearance = LauncherAppearance(defaults: defaults)
        scrollDirection = .preference(defaults.string(forKey: Self.scrollDirectionKey))
        iconSize = .preference(defaults.string(forKey: Self.iconSizeKey))
        showFrequentApps = defaults.object(forKey: Self.showFrequentAppsKey) as? Bool ?? true
        let storedTheme = defaults.string(forKey: Self.themeKey)
        theme = storedTheme.flatMap(Theme.init(rawValue:)) ?? .system

        let storedLanguage = defaults.string(forKey: Self.languageKey)
        let resolvedLanguage = Language.persistedValue(storedLanguage) ?? Self.defaultLanguage
        language = resolvedLanguage
        systemLanguage = .systemPreferred
        if storedLanguage == nil {
            defaults.set(Self.defaultLanguage.rawValue, forKey: Self.languageKey)
        }
        if storedLanguage == "chinese" {
            defaults.set(resolvedLanguage.rawValue, forKey: Self.languageKey)
        }

        let storedHotkey = defaults.string(forKey: Self.hotkeyKey)
        let resolvedHotkey = HotkeyPreset.persistedValue(storedHotkey) ?? Self.defaultHotkeyPreset
        // Older releases stored a preset and, optionally, a recorded combination.
        let custom = defaults.data(forKey: Self.customHotkeyKey)
            .flatMap { try? JSONDecoder().decode(Hotkey.self, from: $0) }
        activeHotkey = resolvedHotkey.hotkey(customHotkey: custom)
        if storedHotkey != resolvedHotkey.rawValue {
            defaults.set(resolvedHotkey.rawValue, forKey: Self.hotkeyKey)
        }

        hotCorner = defaults.string(forKey: Self.cornerKey).flatMap(LauncherCorner.init(rawValue:)) ?? .disabled
        showDockBadges = defaults.bool(forKey: Self.badgesKey)
        let storedTrackpadGesture = defaults.string(forKey: Self.trackpadGestureKey)
        let resolvedTrackpadGesture = Self.resolvedTrackpadGesturePreference(storedTrackpadGesture)
        trackpadGesture = resolvedTrackpadGesture
        if storedTrackpadGesture != resolvedTrackpadGesture.rawValue {
            defaults.set(
                resolvedTrackpadGesture.rawValue,
                forKey: Self.trackpadGestureKey
            )
        }
        systemAppsPinchGestureEnabled = SystemTrackpadGesturePreferences
            .isAppsPinchGestureEnabled(for: resolvedTrackpadGesture)

        let storedShowMenuBarIcon = defaults.object(
            forKey: Self.showMenuBarIconKey
        ) as? Bool
        showMenuBarIcon = storedShowMenuBarIcon ?? Self.defaultShowMenuBarIcon
        // Preserve a visible entry point for upgrades that hid the menu bar icon.
        // Resolve this once so later menu bar changes never change the Dock mode.
        let storedMode = defaults.object(forKey: Self.backgroundModeKey) as? Bool
        let initialMode = storedMode ?? storedShowMenuBarIcon ?? Self.defaultShowMenuBarIcon
        runInBackground = initialMode
        if storedMode == nil { defaults.set(initialMode, forKey: Self.backgroundModeKey) }
        if storedShowMenuBarIcon == nil {
            defaults.set(
                Self.defaultShowMenuBarIcon,
                forKey: Self.showMenuBarIconKey
            )
        }

        let appliedLoginDefault = defaults.bool(forKey: Self.launchAtLoginDefaultMigrationKey)
        let storedLaunchAtLogin = defaults.object(forKey: Self.launchAtLoginKey) as? Bool
        shouldOfferLaunchAtLogin = Self.needsLoginChoice(
            storedValue: storedLaunchAtLogin, migrationApplied: appliedLoginDefault,
            hasExistingSettings: storedLanguage != nil || storedTheme != nil || storedHotkey != nil
                || storedTrackpadGesture != nil || storedShowMenuBarIcon != nil
        )
        refreshLaunchAtLoginStatus()

        NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)
            .sink { [weak self] _ in
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    let nextLanguage = Language.systemPreferred
                    guard self.systemLanguage != nextLanguage else { return }
                    self.systemLanguage = nextLanguage
                }
            }
            .store(in: &cancellables)
    }

    static func needsLoginChoice(storedValue: Bool?, migrationApplied: Bool, hasExistingSettings: Bool) -> Bool {
        storedValue == nil && !migrationApplied && !hasExistingSettings
    }

    private func recordLoginChoice(_ enabled: Bool) {
        shouldOfferLaunchAtLogin = false
        defaults.set(enabled, forKey: Self.launchAtLoginKey)
        defaults.set(true, forKey: Self.launchAtLoginDefaultMigrationKey)
    }

    func declineLoginOffer() {
        // Declining the offer must not change an existing macOS registration.
        recordLoginChoice(false)
    }

    // Registration is a consequence of an explicit choice only. Opening the
    // app or returning from System Settings must never re-enable a login item.
    func setLaunchAtLogin(_ enabled: Bool) {
        recordLoginChoice(enabled)
        let service = SMAppService.mainApp
        launchAtLoginError = nil
        requestedLoginState = enabled
        do {
            if enabled {
                if service.status != .enabled && service.status != .requiresApproval {
                    try service.register()
                }
            } else if service.status == .enabled || service.status == .requiresApproval {
                try service.unregister()
            }
        } catch {
            launchAtLoginError = error.localizedDescription
        }
        refreshLaunchAtLoginStatus()
    }

    func refreshLaunchAtLoginStatus() {
        switch SMAppService.mainApp.status {
        case .enabled:
            launchAtLogin = true
            launchAtLoginState = .enabled
        case .requiresApproval:
            launchAtLogin = true
            launchAtLoginState = .requiresApproval
        case .notRegistered, .notFound:
            // A development build outside /Applications may report notFound
            // before registration. Only show a failure after a user request.
            launchAtLogin = false
            launchAtLoginState = .disabled
        @unknown default:
            launchAtLogin = false
            launchAtLoginState = .unavailable
        }
        if launchAtLogin { shouldOfferLaunchAtLogin = false }
        if let requested = requestedLoginState {
            if requested == launchAtLogin {
                requestedLoginState = nil
                launchAtLoginError = nil
            } else {
                launchAtLoginState = .unavailable
            }
        }
    }

    func refreshGlobalShortcutRegistration() {
        let state = HotkeyService.shared.registrationState
        if shortcutRegistrationState != state { shortcutRegistrationState = state }
    }

    func updateTrackpadServiceStatus(_ status: TrackpadGestureService.Status) {
        if trackpadServiceStatus != status { trackpadServiceStatus = status }
    }

    func refreshSystemTrackpadGestureConflict() {
        let nextValue = SystemTrackpadGesturePreferences.isAppsPinchGestureEnabled(
            for: trackpadGesture
        )
        if systemAppsPinchGestureEnabled != nextValue {
            systemAppsPinchGestureEnabled = nextValue
        }
    }

    func openTrackpadSettings() {
        openSystemSettings(
            urls: [
                "x-apple.systempreferences:com.apple.Trackpad-Settings.extension",
                "x-apple.systempreferences:com.apple.preference.trackpad"
            ]
        )
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    var shortcutHasLikelyConflict: Bool {
        activeHotkey?.isLikelySystemShortcut == true
    }

    func setRecordedHotkey(_ hotkey: Hotkey?) {
        let accepted = HotkeyService.shared.replace(with: hotkey)
        shortcutRejected = !accepted
        refreshGlobalShortcutRegistration()
        guard accepted else { return }
        activeHotkey = hotkey
        if let hotkey, let data = try? JSONEncoder().encode(hotkey) {
            defaults.set(data, forKey: Self.customHotkeyKey)
            defaults.set(HotkeyPreset.custom.rawValue, forKey: Self.hotkeyKey)
        } else {
            defaults.set(HotkeyPreset.none.rawValue, forKey: Self.hotkeyKey)
            defaults.removeObject(forKey: Self.customHotkeyKey)
        }
    }

    func setShortcutRecording(_ isRecording: Bool) {
        HotkeyService.shared.setSuspended(isRecording)
        // The recorder can stop during SwiftUI's dismantleNSView.
        DispatchQueue.main.async { [weak self] in self?.refreshGlobalShortcutRegistration() }
    }

    func refreshTrackpadServiceIfNeeded() {
        TrackpadGestureService.shared.retryIfNeeded(preset: effectiveTrackpadGesture)
        updateTrackpadServiceStatus(TrackpadGestureService.shared.currentStatus())
    }

    static func resolvedTrackpadGesturePreference(_ value: String?) -> TrackpadGesturePreset {
        value.flatMap(TrackpadGesturePreset.init(rawValue:)) ?? defaultTrackpadGesture
    }

    var colorScheme: ColorScheme? {
        switch theme {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var hasSystemAppsGestureConflict: Bool {
        trackpadGesture != .disabled && systemAppsPinchGestureEnabled
    }

    var effectiveTrackpadGesture: TrackpadGesturePreset {
        hasSystemAppsGestureConflict ? .disabled : trackpadGesture
    }

    var trackpadStatusText: String {
        switch trackpadServiceStatus {
        case .running: return text(.trackpadReady)
        case .receiving: return text(.trackpadReceiving)
        case .disabled: return text(.trackpadOff)
        case .unavailable, .failed: return text(.trackpadUnavailable)
        }
    }

    private func openSystemSettings(urls: [String]) {
        for value in urls {
            guard let url = URL(string: value) else { continue }
            if NSWorkspace.shared.open(url) { return }
        }
        NSWorkspace.shared.openApplication(
            at: URL(filePath: "/System/Applications/System Settings.app"),
            configuration: NSWorkspace.OpenConfiguration()
        )
    }

}
