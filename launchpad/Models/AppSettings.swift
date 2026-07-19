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

        var systemImage: String {
            switch self {
            case .system: return "circle.lefthalf.filled"
            case .light: return "sun.max"
            case .dark: return "moon"
            }
        }
    }

    enum Language: String, CaseIterable, Identifiable {
        case system
        case simplifiedChinese
        case traditionalChinese
        case japanese
        case korean
        case english
        case french
        case german
        case arabic

        var id: String { rawValue }

        var resolved: Language {
            self == .system ? Self.systemPreferred : self
        }

        var isRightToLeft: Bool { resolved == .arabic }

        var localeIdentifier: String {
            switch self {
            case .system: return Self.systemPreferred.localeIdentifier
            case .simplifiedChinese: return "zh-Hans"
            case .traditionalChinese: return "zh-Hant"
            case .japanese: return "ja"
            case .korean: return "ko"
            case .english: return "en"
            case .french: return "fr"
            case .german: return "de"
            case .arabic: return "ar"
            }
        }

        var title: String {
            switch self {
            case .system: return "Follow System"
            case .simplifiedChinese: return "简体中文"
            case .traditionalChinese: return "繁體中文"
            case .japanese: return "日本語"
            case .korean: return "한국어"
            case .english: return "English"
            case .french: return "Français"
            case .german: return "Deutsch"
            case .arabic: return "العربية"
            }
        }

        static func persistedValue(_ value: String?) -> Language? {
            guard let value else { return nil }
            // Versions before multilingual settings were completed exposed a
            // duplicate generic-Chinese option under this raw value.
            if value == "chinese" { return .simplifiedChinese }
            return Language(rawValue: value)
        }

        static var systemPreferred: Language {
            let identifier = Locale.preferredLanguages.first?.lowercased() ?? "en"
            if identifier.hasPrefix("zh-hant") || identifier.hasPrefix("zh-tw") || identifier.hasPrefix("zh-hk") {
                return .traditionalChinese
            }
            if identifier.hasPrefix("zh") { return .simplifiedChinese }
            if identifier.hasPrefix("ja") { return .japanese }
            if identifier.hasPrefix("ko") { return .korean }
            if identifier.hasPrefix("fr") { return .french }
            if identifier.hasPrefix("de") { return .german }
            if identifier.hasPrefix("ar") { return .arabic }
            return .english
        }
    }

    enum HotkeyPreset: String, CaseIterable, Identifiable {
        case none
        case commandF4
        case commandBacktick
        case optionSpace
        case controlSpace
        case commandOptionSpace
        case custom

        var id: String { rawValue }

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

        var displayName: String {
            switch self {
            case .none: return "无"
            case .commandF4: return "⌘F4"
            case .commandBacktick: return "⌘`"
            case .optionSpace: return "⌥ Space"
            case .controlSpace: return "⌃ Space"
            case .commandOptionSpace: return "⌘⌥ Space"
            case .custom: return "Custom"
            }
        }

        static func persistedValue(_ value: String?) -> HotkeyPreset? {
            guard let value else { return nil }
            // Migrate the unreliable bare-F4 preset used by older builds.
            if value == "f4" { return .commandF4 }
            return HotkeyPreset(rawValue: value)
        }
    }

    enum TextKey: String, CaseIterable {
        case settings
        case settingsTitle
        case settingsSubtitle
        case general
        case appearance
        case shortcuts
        case layout
        case about
        case window
        case closeWindow
        case theme
        case themeSystem
        case themeLight
        case themeDark
        case language
        case languageSystem
        case launchAtLogin
        case showMenuBarIcon
        case launchAtLoginEnabled
        case launchAtLoginRequiresApproval
        case launchAtLoginUnavailable
        case openLoginItemsSettings
        case hotkey
        case hotkeyNone
        case hotkeyCustom
        case recordShortcut
        case recordingShortcut
        case shortcutConflictWarning
        case shortcutRequirement
        case shortcutOverrideReady
        case shortcutOverrideNeedsPermission
        case keyboardAndTrackpad
        case pageNavigationShortcut
        case inputMonitoring
        case accessibility
        case permissionGranted
        case permissionRequired
        case grantPermission
        case openAccessibilitySettings
        case openKeyboardSettings
        case trackpadGesture
        case trackpadOff
        case trackpadThumbThreeFingers
        case trackpadThumbFourFingers
        case trackpadPinchBehavior
        case trackpadReady
        case trackpadUnavailable
        case trackpadPrivateAPIHint
        case gestureConflictHint
        case systemAppsGestureConflictTitle
        case systemAppsGestureConflictMessage
        case openTrackpadSettings
        case layoutDescription
        case layoutFixedGrid
        case refreshApplications
        case resetLayout
        case resetLayoutTitle
        case resetLayoutMessage
        case revealLayoutFile
        case exportLayout
        case importLayout
        case operationComplete
        case applicationVersion
        case dataLocation
        case openOrbitPad
        case quit
        case search
        case searchHint
        case open
        case showInFinder
        case removeFromOrbitPad
        case rearrange
        case folderPlaceholder
        case folderAccessibility
        case folderHint
        case appHint
        case pageAccessibility
        case gridItemAccessibility
        case moveToTrashTitle
        case moveToTrash
        case cancel
        case moveToTrashMessage
        case unableToMoveToTrash
        case ok
    }

    @Published var theme: Theme {
        didSet {
            UserDefaults.standard.set(theme.rawValue, forKey: Self.themeKey)
        }
    }

    @Published var language: Language {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: Self.languageKey)
        }
    }

    @Published private(set) var systemLanguage: Language

    @Published var launchAtLogin: Bool = false {
        didSet {
            UserDefaults.standard.set(launchAtLogin, forKey: Self.launchAtLoginKey)
            DispatchQueue.main.async { [weak self] in
                self?.applyLaunchAtLogin()
            }
        }
    }

    @Published var showMenuBarIcon: Bool {
        didSet {
            UserDefaults.standard.set(showMenuBarIcon, forKey: Self.showMenuBarIconKey)
        }
    }

    @Published var hotkeyPreset: HotkeyPreset {
        didSet {
            UserDefaults.standard.set(hotkeyPreset.rawValue, forKey: Self.hotkeyKey)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                HotkeyService.shared.update(self.activeHotkey)
                if self.hotkeyPreset == .commandF4 {
                    self.requestGlobalShortcutPermissionsIfNeeded()
                } else {
                    self.refreshGlobalShortcutPermissions()
                }
            }
        }
    }

    @Published private(set) var customHotkey: Hotkey? {
        didSet {
            if let customHotkey,
               let data = try? JSONEncoder().encode(customHotkey) {
                UserDefaults.standard.set(data, forKey: Self.customHotkeyKey)
            } else {
                UserDefaults.standard.removeObject(forKey: Self.customHotkeyKey)
            }
        }
    }

    @Published var trackpadGesture: TrackpadGesturePreset {
        didSet {
            UserDefaults.standard.set(trackpadGesture.rawValue, forKey: Self.trackpadGestureKey)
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

    @Published private(set) var inputMonitoringPermission: HotkeyService.PermissionState = .required
    @Published private(set) var accessibilityPermission: HotkeyService.PermissionState = .required
    @Published private(set) var trackpadServiceStatus: TrackpadGestureService.Status = .disabled
    @Published private(set) var systemAppsPinchGestureEnabled = false
    @Published private(set) var launchAtLoginState: LaunchAtLoginState = .disabled
    @Published private(set) var launchAtLoginError: String?

    private static let themeKey = "OrbitPad.settings.theme"
    private static let languageKey = "OrbitPad.settings.language"
    private static let launchAtLoginKey = "OrbitPad.settings.launchAtLogin"
    private static let launchAtLoginDefaultMigrationKey = "OrbitPad.settings.launchAtLoginDefault.v2"
    private static let showMenuBarIconKey = "OrbitPad.settings.showMenuBarIcon"
    private static let hotkeyKey = "OrbitPad.settings.hotkey"
    private static let customHotkeyKey = "OrbitPad.settings.customHotkey"
    private static let trackpadGestureKey = "OrbitPad.settings.trackpadGesture"
    private static let trackpadGestureDefaultMigrationKey =
        "OrbitPad.settings.trackpadGestureDefault.v2"
    static let defaultLanguage: Language = .system
    static let defaultLaunchAtLogin = true
    static let defaultShowMenuBarIcon = true
    static let defaultHotkeyPreset: HotkeyPreset = .commandF4
    static let defaultTrackpadGesture: TrackpadGesturePreset = .fourFingerPinch
    private var cancellables = Set<AnyCancellable>()

    init() {
        let storedTheme = UserDefaults.standard.string(forKey: Self.themeKey)
        theme = storedTheme.flatMap(Theme.init(rawValue:)) ?? .system

        let storedLanguage = UserDefaults.standard.string(forKey: Self.languageKey)
        let resolvedLanguage = Language.persistedValue(storedLanguage) ?? Self.defaultLanguage
        language = resolvedLanguage
        systemLanguage = .systemPreferred
        if storedLanguage == nil {
            UserDefaults.standard.set(Self.defaultLanguage.rawValue, forKey: Self.languageKey)
        }
        if storedLanguage == "chinese" {
            UserDefaults.standard.set(resolvedLanguage.rawValue, forKey: Self.languageKey)
        }

        let storedHotkey = UserDefaults.standard.string(forKey: Self.hotkeyKey)
        let resolvedHotkey = HotkeyPreset.persistedValue(storedHotkey) ?? Self.defaultHotkeyPreset
        hotkeyPreset = resolvedHotkey
        if storedHotkey != resolvedHotkey.rawValue {
            UserDefaults.standard.set(resolvedHotkey.rawValue, forKey: Self.hotkeyKey)
        }
        if let data = UserDefaults.standard.data(forKey: Self.customHotkeyKey) {
            customHotkey = try? JSONDecoder().decode(Hotkey.self, from: data)
        } else {
            customHotkey = nil
        }

        let storedTrackpadGesture = UserDefaults.standard.string(forKey: Self.trackpadGestureKey)
        let storedTrackpadPreset = storedTrackpadGesture.flatMap(TrackpadGesturePreset.init(rawValue:))
        let trackpadDefaultMigrationApplied = UserDefaults.standard.bool(
            forKey: Self.trackpadGestureDefaultMigrationKey
        )
        let resolvedTrackpadGesture = Self.resolvedTrackpadGesturePreference(
            storedValue: storedTrackpadPreset,
            migrationApplied: trackpadDefaultMigrationApplied
        )
        trackpadGesture = resolvedTrackpadGesture
        if storedTrackpadGesture != resolvedTrackpadGesture.rawValue {
            UserDefaults.standard.set(
                resolvedTrackpadGesture.rawValue,
                forKey: Self.trackpadGestureKey
            )
        }
        if !trackpadDefaultMigrationApplied {
            UserDefaults.standard.set(true, forKey: Self.trackpadGestureDefaultMigrationKey)
        }
        inputMonitoringPermission = HotkeyService.shared.permissionState
        accessibilityPermission = HotkeyService.shared.accessibilityPermissionState
        systemAppsPinchGestureEnabled = SystemTrackpadGesturePreferences
            .isAppsPinchGestureEnabled(for: resolvedTrackpadGesture)

        let storedShowMenuBarIcon = UserDefaults.standard.object(
            forKey: Self.showMenuBarIconKey
        ) as? Bool
        showMenuBarIcon = storedShowMenuBarIcon ?? Self.defaultShowMenuBarIcon
        if storedShowMenuBarIcon == nil {
            UserDefaults.standard.set(
                Self.defaultShowMenuBarIcon,
                forKey: Self.showMenuBarIconKey
            )
        }

        let appliedLoginDefault = UserDefaults.standard.bool(forKey: Self.launchAtLoginDefaultMigrationKey)
        let storedLaunchAtLogin = UserDefaults.standard.object(forKey: Self.launchAtLoginKey) as? Bool
        launchAtLogin = Self.resolvedLaunchAtLoginPreference(
            storedValue: storedLaunchAtLogin,
            migrationApplied: appliedLoginDefault
        )
        if !appliedLoginDefault {
            // One-time migration: older development builds persisted `false`
            // before launch-at-login became the product default.
            UserDefaults.standard.set(Self.defaultLaunchAtLogin, forKey: Self.launchAtLoginKey)
            UserDefaults.standard.set(true, forKey: Self.launchAtLoginDefaultMigrationKey)
        }
        applyLaunchAtLogin()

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

    func applyLaunchAtLogin() {
        let service = SMAppService.mainApp
        launchAtLoginError = nil
        do {
            if launchAtLogin {
                switch service.status {
                case .enabled, .requiresApproval:
                    break
                case .notRegistered, .notFound:
                    try service.register()
                @unknown default:
                    try service.register()
                }
            } else if service.status != .notRegistered {
                try service.unregister()
            }
        } catch {
            launchAtLoginError = error.localizedDescription
        }
        refreshLaunchAtLoginState()
    }

    func refreshLaunchAtLoginStatus() {
        refreshLaunchAtLoginState()
        if launchAtLogin, SMAppService.mainApp.status == .notRegistered {
            applyLaunchAtLogin()
        }
    }

    func refreshGlobalShortcutPermissions(rebuildEventTap: Bool = false) {
        if rebuildEventTap {
            HotkeyService.shared.refreshPermissions()
        }
        inputMonitoringPermission = HotkeyService.shared.permissionState
        accessibilityPermission = HotkeyService.shared.accessibilityPermissionState
    }

    func requestGlobalShortcutPermissionsIfNeeded() {
        if HotkeyService.shared.accessibilityPermissionState == .required {
            _ = HotkeyService.shared.requestAccessibilityPermission()
        }
        refreshGlobalShortcutPermissions(rebuildEventTap: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.refreshGlobalShortcutPermissions(rebuildEventTap: true)
        }
    }

    func requestInputMonitoringPermission() {
        _ = HotkeyService.shared.requestInputMonitoringPermission()
        refreshGlobalShortcutPermissions()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.refreshGlobalShortcutPermissions(rebuildEventTap: true)
        }
    }

    func requestAccessibilityPermission() {
        _ = HotkeyService.shared.requestAccessibilityPermission()
        refreshGlobalShortcutPermissions()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.refreshGlobalShortcutPermissions(rebuildEventTap: true)
        }
    }

    func updateTrackpadServiceStatus(_ status: TrackpadGestureService.Status) {
        trackpadServiceStatus = status
    }

    func refreshSystemTrackpadGestureConflict() {
        let nextValue = SystemTrackpadGesturePreferences.isAppsPinchGestureEnabled(
            for: trackpadGesture
        )
        if systemAppsPinchGestureEnabled != nextValue {
            systemAppsPinchGestureEnabled = nextValue
        }
    }

    func openInputMonitoringSettings() {
        openSystemSettings(
            urls: [
                "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent",
                "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ListenEvent"
            ]
        )
    }

    func openAccessibilitySettings() {
        openSystemSettings(
            urls: [
                "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
                "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility"
            ]
        )
    }

    func openKeyboardSettings() {
        openSystemSettings(
            urls: [
                "x-apple.systempreferences:com.apple.Keyboard-Settings.extension",
                "x-apple.systempreferences:com.apple.preference.keyboard"
            ]
        )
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

    var shortcutOverrideReady: Bool {
        HotkeyService.shared.canOverrideSystemShortcut
    }

    var activeHotkey: Hotkey? {
        hotkeyPreset.hotkey(customHotkey: customHotkey)
    }

    var shortcutHasLikelyConflict: Bool {
        activeHotkey?.isLikelySystemShortcut == true
    }

    func setRecordedHotkey(_ hotkey: Hotkey?) {
        customHotkey = hotkey
        hotkeyPreset = hotkey == nil ? .none : .custom
    }

    func setShortcutRecording(_ isRecording: Bool) {
        HotkeyService.shared.setSuspended(isRecording)
    }

    func refreshTrackpadServiceIfNeeded() {
        TrackpadGestureService.shared.retryIfNeeded(preset: effectiveTrackpadGesture)
        updateTrackpadServiceStatus(TrackpadGestureService.shared.currentStatus())
    }

    static func resolvedLaunchAtLoginPreference(
        storedValue: Bool?,
        migrationApplied: Bool
    ) -> Bool {
        migrationApplied ? (storedValue ?? defaultLaunchAtLogin) : defaultLaunchAtLogin
    }

    static func resolvedTrackpadGesturePreference(
        storedValue: TrackpadGesturePreset?,
        migrationApplied: Bool
    ) -> TrackpadGesturePreset {
        if !migrationApplied, storedValue == nil || storedValue == .disabled {
            return defaultTrackpadGesture
        }
        return storedValue ?? defaultTrackpadGesture
    }

    private func refreshLaunchAtLoginState() {
        switch SMAppService.mainApp.status {
        case .enabled:
            launchAtLoginState = .enabled
        case .requiresApproval:
            launchAtLoginState = .requiresApproval
        case .notRegistered:
            launchAtLoginState = launchAtLogin ? .unavailable : .disabled
        case .notFound:
            launchAtLoginState = .unavailable
        @unknown default:
            launchAtLoginState = .unavailable
        }
    }

    var colorScheme: ColorScheme? {
        switch theme {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var layoutDirection: LayoutDirection {
        effectiveLanguage.isRightToLeft ? .rightToLeft : .leftToRight
    }

    var locale: Locale {
        Locale(identifier: effectiveLanguage.localeIdentifier)
    }

    var effectiveLanguage: Language {
        language == .system ? systemLanguage : language
    }

    func title(for theme: Theme) -> String {
        switch theme {
        case .system: return text(.themeSystem)
        case .light: return text(.themeLight)
        case .dark: return text(.themeDark)
        }
    }

    func title(for language: Language) -> String {
        language == .system ? text(.languageSystem) : language.title
    }

    func title(for hotkeyPreset: HotkeyPreset) -> String {
        switch hotkeyPreset {
        case .none:
            return text(.hotkeyNone)
        case .custom:
            return customHotkey?.displayName ?? text(.hotkeyCustom)
        default:
            return hotkeyPreset.displayName
        }
    }

    func title(for gesture: TrackpadGesturePreset) -> String {
        switch gesture {
        case .disabled: return text(.trackpadOff)
        case .fourFingerPinch: return text(.trackpadThumbThreeFingers)
        case .fiveFingerPinch: return text(.trackpadThumbFourFingers)
        }
    }

    var trackpadGestureDescription: String {
        switch trackpadGesture {
        case .disabled:
            return ""
        case .fourFingerPinch, .fiveFingerPinch:
            return text(.trackpadPinchBehavior)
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
        case .disabled: return text(.trackpadOff)
        case .unavailable, .failed: return text(.trackpadUnavailable)
        }
    }

    func text(_ key: TextKey) -> String {
        Self.localized[key]?[effectiveLanguage] ?? Self.localized[key]?[.english] ?? key.rawValue
    }

    static func currentText(_ key: TextKey) -> String {
        let stored = UserDefaults.standard.string(forKey: languageKey)
        let language = (Language.persistedValue(stored) ?? .system).resolved
        return localized[key]?[language] ?? localized[key]?[.english] ?? key.rawValue
    }

    static var missingLocalizationEntries: [String] {
        TextKey.allCases.flatMap { key in
            Language.allCases.filter { $0 != .system }.compactMap { language in
                localized[key]?[language] == nil ? "\(key.rawValue).\(language.rawValue)" : nil
            }
        }
    }

    static var localizationFormatMismatches: [String] {
        TextKey.allCases.flatMap { key -> [String] in
            guard let translations = localized[key],
                  let english = translations[.english] else { return [] }
            let expected = formatSignature(english)
            return Language.allCases.filter { $0 != .system }.compactMap { language in
                guard let value = translations[language] else { return nil }
                return formatSignature(value) == expected
                    ? nil
                    : "\(key.rawValue).\(language.rawValue)"
            }
        }
    }

    func format(_ key: TextKey, _ values: CVarArg...) -> String {
        String(format: text(key), locale: locale, arguments: values)
    }

    private static func formatSignature(_ value: String) -> [String] {
        let pattern = #"%(?:(\d+)\$)?([@diu])"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(value.startIndex..<value.endIndex, in: value)
        var implicitPosition = 1
        return expression.matches(in: value, range: range).map { match in
            let explicitRange = match.range(at: 1)
            let typeRange = match.range(at: 2)
            let position: Int
            if explicitRange.location != NSNotFound,
               let swiftRange = Range(explicitRange, in: value),
               let explicit = Int(value[swiftRange]) {
                position = explicit
            } else {
                position = implicitPosition
                implicitPosition += 1
            }
            let type = Range(typeRange, in: value).map { String(value[$0]) } ?? "?"
            return "\(position):\(type)"
        }.sorted()
    }

    private func openSystemSettings(urls: [String]) {
        for value in urls {
            guard let url = URL(string: value) else { continue }
            if NSWorkspace.shared.open(url) { return }
        }
        NSWorkspace.shared.openApplication(
            at: URL(fileURLWithPath: "/System/Applications/System Settings.app"),
            configuration: NSWorkspace.OpenConfiguration()
        )
    }

    private static let localized: [TextKey: [Language: String]] = [
        .settings: [
            .simplifiedChinese: "设置", .traditionalChinese: "設定", .japanese: "設定", .korean: "설정",
            .english: "Settings", .french: "Réglages", .german: "Einstellungen", .arabic: "الإعدادات"
        ],
        .settingsTitle: [
            .simplifiedChinese: "LaunchSpace 设置", .traditionalChinese: "LaunchSpace 設定", .japanese: "LaunchSpace 設定", .korean: "LaunchSpace 설정",
            .english: "LaunchSpace Settings", .french: "Réglages LaunchSpace", .german: "LaunchSpace Einstellungen", .arabic: "إعدادات LaunchSpace"
        ],
        .settingsSubtitle: [
            .simplifiedChinese: "调整 LaunchSpace 的显示偏好。", .traditionalChinese: "調整 LaunchSpace 的顯示偏好。", .japanese: "LaunchSpace の表示設定を調整します。", .korean: "LaunchSpace의 표시 환경설정을 조정합니다.",
            .english: "Adjust LaunchSpace display preferences.", .french: "Ajustez les préférences d’affichage de LaunchSpace.", .german: "Passe die Anzeigeeinstellungen von LaunchSpace an.", .arabic: "اضبط تفضيلات عرض LaunchSpace."
        ],
        .general: [
            .simplifiedChinese: "通用", .traditionalChinese: "一般", .japanese: "一般", .korean: "일반",
            .english: "General", .french: "Général", .german: "Allgemein", .arabic: "عام"
        ],
        .appearance: [
            .simplifiedChinese: "外观", .traditionalChinese: "外觀", .japanese: "外観", .korean: "모양",
            .english: "Appearance", .french: "Apparence", .german: "Erscheinungsbild", .arabic: "المظهر"
        ],
        .shortcuts: [
            .simplifiedChinese: "快捷键与手势", .traditionalChinese: "快捷鍵與手勢", .japanese: "ショートカットとジェスチャ", .korean: "단축키 및 제스처",
            .english: "Shortcuts & Gestures", .french: "Raccourcis et gestes", .german: "Kurzbefehle & Gesten", .arabic: "الاختصارات والإيماءات"
        ],
        .layout: [
            .simplifiedChinese: "布局", .traditionalChinese: "佈局", .japanese: "レイアウト", .korean: "레이아웃",
            .english: "Layout", .french: "Disposition", .german: "Layout", .arabic: "التخطيط"
        ],
        .about: [
            .simplifiedChinese: "关于", .traditionalChinese: "關於", .japanese: "このアプリについて", .korean: "정보",
            .english: "About", .french: "À propos", .german: "Über", .arabic: "حول"
        ],
        .window: [
            .simplifiedChinese: "窗口", .traditionalChinese: "視窗", .japanese: "ウインドウ", .korean: "윈도우",
            .english: "Window", .french: "Fenêtre", .german: "Fenster", .arabic: "نافذة"
        ],
        .closeWindow: [
            .simplifiedChinese: "关闭窗口", .traditionalChinese: "關閉視窗", .japanese: "ウインドウを閉じる", .korean: "윈도우 닫기",
            .english: "Close Window", .french: "Fermer la fenêtre", .german: "Fenster schließen", .arabic: "إغلاق النافذة"
        ],
        .theme: [
            .simplifiedChinese: "主题", .traditionalChinese: "主題", .japanese: "テーマ", .korean: "테마",
            .english: "Theme", .french: "Thème", .german: "Design", .arabic: "السمة"
        ],
        .themeSystem: [
            .simplifiedChinese: "跟随系统", .traditionalChinese: "跟隨系統", .japanese: "システム設定", .korean: "시스템 설정",
            .english: "System", .french: "Système", .german: "System", .arabic: "النظام"
        ],
        .themeLight: [
            .simplifiedChinese: "浅色", .traditionalChinese: "淺色", .japanese: "ライト", .korean: "라이트",
            .english: "Light", .french: "Clair", .german: "Hell", .arabic: "فاتح"
        ],
        .themeDark: [
            .simplifiedChinese: "深色", .traditionalChinese: "深色", .japanese: "ダーク", .korean: "다크",
            .english: "Dark", .french: "Sombre", .german: "Dunkel", .arabic: "داكن"
        ],
        .language: [
            .simplifiedChinese: "语言", .traditionalChinese: "語言", .japanese: "言語", .korean: "언어",
            .english: "Language", .french: "Langue", .german: "Sprache", .arabic: "اللغة"
        ],
        .languageSystem: [
            .simplifiedChinese: "跟随系统", .traditionalChinese: "跟隨系統", .japanese: "システムに従う", .korean: "시스템 설정 따르기",
            .english: "Follow System", .french: "Selon le système", .german: "Systemeinstellung", .arabic: "اتباع النظام"
        ],
        .launchAtLogin: [
            .simplifiedChinese: "开机启动", .traditionalChinese: "登入時啟動", .japanese: "ログイン時に起動", .korean: "로그인 시 실행",
            .english: "Launch at Login", .french: "Lancer à l’ouverture de session", .german: "Beim Anmelden starten", .arabic: "التشغيل عند تسجيل الدخول"
        ],
        .showMenuBarIcon: [
            .simplifiedChinese: "在菜单栏中显示图标", .traditionalChinese: "在選單列中顯示圖示", .japanese: "メニューバーにアイコンを表示", .korean: "메뉴 막대에 아이콘 표시",
            .english: "Show Icon in Menu Bar", .french: "Afficher l’icône dans la barre des menus", .german: "Symbol in der Menüleiste anzeigen", .arabic: "إظهار الأيقونة في شريط القوائم"
        ],
        .launchAtLoginEnabled: [
            .simplifiedChinese: "已加入系统登录项", .traditionalChinese: "已加入系統登入項目", .japanese: "ログイン項目に追加済み", .korean: "로그인 항목에 추가됨",
            .english: "Added to Login Items", .french: "Ajouté aux éléments d’ouverture", .german: "Zu Anmeldeobjekten hinzugefügt", .arabic: "تمت الإضافة إلى عناصر تسجيل الدخول"
        ],
        .launchAtLoginRequiresApproval: [
            .simplifiedChinese: "需要在系统设置中允许 LaunchSpace", .traditionalChinese: "需要在系統設定中允許 LaunchSpace", .japanese: "システム設定で LaunchSpace の許可が必要です", .korean: "시스템 설정에서 LaunchSpace를 허용해야 합니다",
            .english: "Allow LaunchSpace in System Settings", .french: "Autorisez LaunchSpace dans Réglages Système", .german: "LaunchSpace in den Systemeinstellungen erlauben", .arabic: "اسمح لـ LaunchSpace في إعدادات النظام"
        ],
        .launchAtLoginUnavailable: [
            .simplifiedChinese: "暂时无法注册登录项", .traditionalChinese: "暫時無法註冊登入項目", .japanese: "ログイン項目を登録できません", .korean: "로그인 항목을 등록할 수 없음",
            .english: "Unable to register the login item", .french: "Impossible d’enregistrer l’élément d’ouverture", .german: "Anmeldeobjekt konnte nicht registriert werden", .arabic: "تعذر تسجيل عنصر تسجيل الدخول"
        ],
        .openLoginItemsSettings: [
            .simplifiedChinese: "打开登录项设置", .traditionalChinese: "打開登入項目設定", .japanese: "ログイン項目設定を開く", .korean: "로그인 항목 설정 열기",
            .english: "Open Login Items Settings", .french: "Ouvrir les éléments d’ouverture", .german: "Anmeldeobjekte öffnen", .arabic: "فتح إعدادات عناصر تسجيل الدخول"
        ],
        .hotkey: [
            .simplifiedChinese: "快捷键", .traditionalChinese: "快捷鍵", .japanese: "ショートカット", .korean: "단축키",
            .english: "Shortcut", .french: "Raccourci", .german: "Kurzbefehl", .arabic: "اختصار لوحة المفاتيح"
        ],
        .hotkeyNone: [
            .simplifiedChinese: "无", .traditionalChinese: "無", .japanese: "なし", .korean: "없음",
            .english: "None", .french: "Aucun", .german: "Keine", .arabic: "بدون"
        ],
        .hotkeyCustom: [
            .simplifiedChinese: "自定义", .traditionalChinese: "自訂", .japanese: "カスタム", .korean: "사용자 설정",
            .english: "Custom", .french: "Personnalisé", .german: "Eigener", .arabic: "مخصص"
        ],
        .recordShortcut: [
            .simplifiedChinese: "录制快捷键", .traditionalChinese: "錄製快捷鍵", .japanese: "ショートカットを記録", .korean: "단축키 기록",
            .english: "Record Shortcut", .french: "Enregistrer le raccourci", .german: "Kurzbefehl aufnehmen", .arabic: "تسجيل الاختصار"
        ],
        .recordingShortcut: [
            .simplifiedChinese: "请按快捷键…", .traditionalChinese: "請按快捷鍵…", .japanese: "キーを押してください…", .korean: "단축키를 누르십시오…",
            .english: "Press shortcut…", .french: "Appuyez sur le raccourci…", .german: "Kurzbefehl drücken…", .arabic: "اضغط الاختصار…"
        ],
        .shortcutConflictWarning: [
            .simplifiedChinese: "该组合通常已被 macOS 使用；授权后 LaunchSpace 会尝试优先接管。", .traditionalChinese: "此組合通常已被 macOS 使用；授權後 LaunchSpace 會嘗試優先接管。", .japanese: "この組み合わせは通常 macOS が使用します。許可後に LaunchSpace が優先取得を試みます。", .korean: "이 조합은 일반적으로 macOS에서 사용합니다. 권한을 부여하면 LaunchSpace가 우선 처리를 시도합니다.",
            .english: "macOS commonly uses this combination. LaunchSpace will try to take priority after permission is granted.", .french: "Cette combinaison est généralement utilisée par macOS. LaunchSpace tentera d’être prioritaire après autorisation.", .german: "Diese Kombination wird meist von macOS verwendet. Nach der Freigabe versucht LaunchSpace, sie vorrangig zu übernehmen.", .arabic: "يستخدم macOS هذه المجموعة عادةً. سيحاول LaunchSpace إعطاءها الأولوية بعد منح الإذن."
        ],
        .shortcutRequirement: [
            .simplifiedChinese: "普通按键需要至少一个修饰键；功能键可单独使用。按 Delete 清除，Esc 取消。", .traditionalChinese: "一般按鍵需要至少一個修飾鍵；功能鍵可單獨使用。按 Delete 清除，Esc 取消。", .japanese: "通常のキーには修飾キーが必要です。ファンクションキーは単独で使えます。Delete で消去、Esc で取消します。", .korean: "일반 키에는 보조 키가 필요합니다. 기능 키는 단독으로 사용할 수 있습니다. Delete로 지우고 Esc로 취소합니다.",
            .english: "Regular keys require a modifier; function keys may be used alone. Delete clears and Escape cancels.", .french: "Les touches ordinaires exigent un modificateur ; les touches de fonction peuvent être utilisées seules. Suppr efface et Échap annule.", .german: "Normale Tasten benötigen eine Zusatztaste; Funktionstasten können allein verwendet werden. Löschen entfernt, Escape bricht ab.", .arabic: "تتطلب المفاتيح العادية مفتاح تعديل، ويمكن استخدام مفاتيح الوظائف منفردة. يحذف Delete الاختصار ويلغي Escape التسجيل."
        ],
        .shortcutOverrideReady: [
            .simplifiedChinese: "Command+F4 已由 LaunchSpace 接管", .traditionalChinese: "Command+F4 已由 LaunchSpace 接管", .japanese: "Command+F4 は LaunchSpace が使用します", .korean: "Command+F4를 LaunchSpace에서 사용 중",
            .english: "Command+F4 is controlled by LaunchSpace", .french: "Command+F4 est contrôlé par LaunchSpace", .german: "Command+F4 wird von LaunchSpace gesteuert", .arabic: "يتحكم LaunchSpace في Command+F4"
        ],
        .shortcutOverrideNeedsPermission: [
            .simplifiedChinese: "授权后才能全局使用 Command+F4", .traditionalChinese: "授權後才能全域使用 Command+F4", .japanese: "Command+F4 をグローバルに使用するには許可が必要です", .korean: "Command+F4를 전역으로 사용하려면 권한이 필요합니다",
            .english: "Permission is required to use Command+F4 globally", .french: "Une autorisation est requise pour utiliser Command+F4 globalement", .german: "Für die globale Verwendung von Command+F4 ist eine Berechtigung erforderlich", .arabic: "يلزم منح الإذن لاستخدام Command+F4 على مستوى النظام"
        ],
        .keyboardAndTrackpad: [
            .simplifiedChinese: "键盘与触控板", .traditionalChinese: "鍵盤與觸控式軌跡板", .japanese: "キーボードとトラックパッド", .korean: "키보드 및 트랙패드",
            .english: "Keyboard & Trackpad", .french: "Clavier et trackpad", .german: "Tastatur & Trackpad", .arabic: "لوحة المفاتيح ولوحة التعقب"
        ],
        .pageNavigationShortcut: [
            .simplifiedChinese: "切换页面", .traditionalChinese: "切換頁面", .japanese: "ページを切り替える", .korean: "페이지 전환",
            .english: "Switch pages", .french: "Changer de page", .german: "Seiten wechseln", .arabic: "التبديل بين الصفحات"
        ],
        .inputMonitoring: [
            .simplifiedChinese: "输入监控", .traditionalChinese: "輸入監控", .japanese: "入力監視", .korean: "입력 모니터링",
            .english: "Input Monitoring", .french: "Surveillance de l’entrée", .german: "Eingabeüberwachung", .arabic: "مراقبة الإدخال"
        ],
        .accessibility: [
            .simplifiedChinese: "辅助功能", .traditionalChinese: "輔助使用", .japanese: "アクセシビリティ", .korean: "손쉬운 사용",
            .english: "Accessibility", .french: "Accessibilité", .german: "Bedienungshilfen", .arabic: "تسهيلات الاستخدام"
        ],
        .permissionGranted: [
            .simplifiedChinese: "已授权", .traditionalChinese: "已授權", .japanese: "許可済み", .korean: "허용됨",
            .english: "Allowed", .french: "Autorisé", .german: "Erlaubt", .arabic: "مسموح"
        ],
        .permissionRequired: [
            .simplifiedChinese: "未授权", .traditionalChinese: "未授權", .japanese: "未許可", .korean: "허용되지 않음",
            .english: "Not Allowed", .french: "Non autorisé", .german: "Nicht erlaubt", .arabic: "غير مسموح"
        ],
        .grantPermission: [
            .simplifiedChinese: "授权", .traditionalChinese: "授權", .japanese: "許可", .korean: "허용",
            .english: "Allow", .french: "Autoriser", .german: "Erlauben", .arabic: "سماح"
        ],
        .openAccessibilitySettings: [
            .simplifiedChinese: "打开辅助功能设置", .traditionalChinese: "打開輔助使用設定", .japanese: "アクセシビリティ設定を開く", .korean: "손쉬운 사용 설정 열기",
            .english: "Open Accessibility Settings", .french: "Ouvrir les réglages d’accessibilité", .german: "Bedienungshilfen öffnen", .arabic: "فتح إعدادات تسهيلات الاستخدام"
        ],
        .openKeyboardSettings: [
            .simplifiedChinese: "打开键盘设置", .traditionalChinese: "打開鍵盤設定", .japanese: "キーボード設定を開く", .korean: "키보드 설정 열기",
            .english: "Open Keyboard Settings", .french: "Ouvrir les réglages du clavier", .german: "Tastatureinstellungen öffnen", .arabic: "فتح إعدادات لوحة المفاتيح"
        ],
        .trackpadGesture: [
            .simplifiedChinese: "触控板手势", .traditionalChinese: "觸控式軌跡板手勢", .japanese: "トラックパッドジェスチャ", .korean: "트랙패드 제스처",
            .english: "Trackpad Gesture", .french: "Geste du trackpad", .german: "Trackpad-Geste", .arabic: "إيماءة لوحة التعقب"
        ],
        .trackpadOff: [
            .simplifiedChinese: "关闭", .traditionalChinese: "關閉", .japanese: "オフ", .korean: "끔",
            .english: "Off", .french: "Désactivé", .german: "Aus", .arabic: "إيقاف"
        ],
        .trackpadThumbThreeFingers: [
            .simplifiedChinese: "拇指+其他三指", .traditionalChinese: "拇指+其他三指", .japanese: "親指 + ほかの3本指", .korean: "엄지 + 다른 세 손가락",
            .english: "Thumb + Three Fingers", .french: "Pouce + trois autres doigts", .german: "Daumen + drei weitere Finger", .arabic: "الإبهام + ثلاثة أصابع أخرى"
        ],
        .trackpadThumbFourFingers: [
            .simplifiedChinese: "拇指+其他四指", .traditionalChinese: "拇指+其他四指", .japanese: "親指 + ほかの4本指", .korean: "엄지 + 다른 네 손가락",
            .english: "Thumb + Four Fingers", .french: "Pouce + quatre autres doigts", .german: "Daumen + vier weitere Finger", .arabic: "الإبهام + أربعة أصابع أخرى"
        ],
        .trackpadPinchBehavior: [
            .simplifiedChinese: "向内捏合显示 LaunchSpace，向外展开隐藏。一次手势只触发一次。", .traditionalChinese: "向內捏合顯示 LaunchSpace，向外展開隱藏。每次手勢只觸發一次。", .japanese: "内側にピンチして LaunchSpace を表示し、外側に広げて非表示にします。1回のジェスチャにつき1回だけ実行されます。", .korean: "안쪽으로 오므리면 LaunchSpace가 표시되고 바깥쪽으로 펼치면 숨겨집니다. 한 번의 제스처에는 한 번만 실행됩니다.",
            .english: "Pinch inward to show LaunchSpace and spread outward to hide it. Each gesture triggers once.", .french: "Pincez vers l’intérieur pour afficher LaunchSpace et écartez les doigts pour le masquer. Chaque geste ne se déclenche qu’une fois.", .german: "Nach innen zusammenziehen zeigt LaunchSpace, nach außen spreizen blendet es aus. Jede Geste wird nur einmal ausgelöst.", .arabic: "اضمم الأصابع للداخل لإظهار LaunchSpace وافردها للخارج لإخفائه. يتم تشغيل كل إيماءة مرة واحدة."
        ],
        .trackpadReady: [
            .simplifiedChinese: "手势监听已启用", .traditionalChinese: "手勢監聽已啟用", .japanese: "ジェスチャ監視は有効です", .korean: "제스처 모니터링이 활성화됨",
            .english: "Gesture monitoring is active", .french: "La détection des gestes est active", .german: "Gestenerkennung ist aktiv", .arabic: "مراقبة الإيماءات نشطة"
        ],
        .trackpadUnavailable: [
            .simplifiedChinese: "当前设备或系统不支持全局触控板手势", .traditionalChinese: "目前裝置或系統不支援全域觸控式軌跡板手勢", .japanese: "このデバイスまたはシステムでは利用できません", .korean: "이 기기에서는 전역 트랙패드 제스처를 사용할 수 없음",
            .english: "Global trackpad gestures are unavailable on this device", .french: "Les gestes globaux du trackpad ne sont pas disponibles", .german: "Globale Trackpad-Gesten sind nicht verfügbar", .arabic: "إيماءات لوحة التعقب العامة غير متاحة"
        ],
        .trackpadPrivateAPIHint: [
            .simplifiedChinese: "该功能使用系统未公开的触控板接口；系统升级后可能需要重新适配。", .traditionalChinese: "此功能使用系統未公開的觸控式軌跡板介面；系統升級後可能需要重新調整。", .japanese: "この機能は非公開のトラックパッドインターフェイスを使用します。OS更新後に再調整が必要な場合があります。", .korean: "이 기능은 문서화되지 않은 트랙패드 인터페이스를 사용하며 macOS 업데이트 후 조정이 필요할 수 있습니다.",
            .english: "This feature uses an undocumented trackpad interface and may require updates after a macOS upgrade.", .french: "Cette fonction utilise une interface de trackpad non documentée et peut nécessiter une mise à jour après macOS.", .german: "Diese Funktion verwendet eine undokumentierte Trackpad-Schnittstelle und muss nach macOS-Updates möglicherweise angepasst werden.", .arabic: "تستخدم هذه الميزة واجهة غير موثقة وقد تحتاج إلى تحديث بعد ترقية macOS."
        ],
        .gestureConflictHint: [
            .simplifiedChinese: "若 macOS 同时响应，请在系统触控板的“更多手势”中关闭“显示桌面”（旧版系统可能显示为 Launchpad 或 App）。", .traditionalChinese: "若 macOS 同時回應，請在系統觸控式軌跡板的「更多手勢」中關閉「顯示桌面」（舊版系統可能顯示為 Launchpad 或 App）。", .japanese: "macOS も反応する場合は、トラックパッドの「その他のジェスチャ」で「デスクトップを表示」をオフにしてください。旧バージョンでは Launchpad または Apps と表示される場合があります。", .korean: "macOS도 반응하면 트랙패드의 ‘추가 제스처’에서 ‘데스크탑 보기’를 끄십시오. 이전 버전에서는 Launchpad 또는 앱으로 표시될 수 있습니다.",
            .english: "If macOS also responds, turn off Show Desktop under Trackpad > More Gestures. Older versions may label it Launchpad or Apps.", .french: "Si macOS réagit aussi, désactivez Afficher le bureau dans Trackpad > Plus de gestes. Les anciennes versions peuvent l’intituler Launchpad ou Apps.", .german: "Wenn macOS ebenfalls reagiert, deaktiviere „Schreibtisch anzeigen“ unter Trackpad > Weitere Gesten. Ältere Versionen nennen die Option möglicherweise Launchpad oder Apps.", .arabic: "إذا استجاب macOS أيضًا، فأوقف «إظهار سطح المكتب» ضمن لوحة التعقب > المزيد من الإيماءات. قد تسميها الإصدارات الأقدم Launchpad أو التطبيقات."
        ],
        .systemAppsGestureConflictTitle: [
            .simplifiedChinese: "系统捏合手势也已开启", .traditionalChinese: "系統捏合手勢也已開啟", .japanese: "システムのピンチジェスチャも有効です", .korean: "시스템 오므리기 제스처도 켜져 있음",
            .english: "The system pinch gesture is also enabled", .french: "Le geste de pincement du système est également activé", .german: "Die systemweite Pinch-Geste ist ebenfalls aktiviert", .arabic: "إيماءة الضم في النظام مفعلة أيضًا"
        ],
        .systemAppsGestureConflictMessage: [
            .simplifiedChinese: "macOS 的“显示桌面”也在使用当前捏合手势。为避免同时打开两个启动器，LaunchSpace 已暂停该手势。请进入系统设置 > 触控板 > 更多手势，关闭“显示桌面”；旧版系统可能显示为 Launchpad 或 App。", .traditionalChinese: "macOS 的「顯示桌面」也在使用目前的捏合手勢。為避免同時開啟兩個啟動器，LaunchSpace 已暫停此手勢。請前往系統設定 > 觸控式軌跡板 > 更多手勢，關閉「顯示桌面」；舊版系統可能顯示為 Launchpad 或 App。", .japanese: "macOS の「デスクトップを表示」も現在のピンチジェスチャを使用しています。2つのランチャーが同時に開かないよう、LaunchSpace はこのジェスチャを一時停止しました。「システム設定」>「トラックパッド」>「その他のジェスチャ」で「デスクトップを表示」をオフにしてください。旧バージョンでは Launchpad または Apps と表示される場合があります。", .korean: "macOS의 ‘데스크탑 보기’도 현재 오므리기 제스처를 사용합니다. 두 런처가 동시에 열리지 않도록 LaunchSpace가 이 제스처를 일시 중지했습니다. 시스템 설정 > 트랙패드 > 추가 제스처에서 ‘데스크탑 보기’를 끄십시오. 이전 버전에서는 Launchpad 또는 앱으로 표시될 수 있습니다.",
            .english: "macOS Show Desktop also uses the selected pinch gesture. LaunchSpace has paused it to prevent both launchers opening together. Go to System Settings > Trackpad > More Gestures and turn off Show Desktop. Older versions may label it Launchpad or Apps.", .french: "Afficher le bureau de macOS utilise aussi le geste de pincement sélectionné. LaunchSpace l’a suspendu pour éviter l’ouverture simultanée des deux lanceurs. Ouvrez Réglages Système > Trackpad > Plus de gestes et désactivez Afficher le bureau. Les anciennes versions peuvent l’intituler Launchpad ou Apps.", .german: "„Schreibtisch anzeigen“ in macOS verwendet ebenfalls die gewählte Pinch-Geste. LaunchSpace hat sie pausiert, damit nicht beide Launcher zugleich geöffnet werden. Öffne Systemeinstellungen > Trackpad > Weitere Gesten und deaktiviere „Schreibtisch anzeigen“. Ältere Versionen nennen die Option möglicherweise Launchpad oder Apps.", .arabic: "يستخدم «إظهار سطح المكتب» في macOS إيماءة الضم المحددة أيضًا. أوقف LaunchSpace هذه الإيماءة مؤقتًا لمنع فتح المشغلين معًا. انتقل إلى إعدادات النظام > لوحة التعقب > المزيد من الإيماءات وأوقف «إظهار سطح المكتب». قد تسميها الإصدارات الأقدم Launchpad أو التطبيقات."
        ],
        .openTrackpadSettings: [
            .simplifiedChinese: "打开触控板设置", .traditionalChinese: "打開觸控式軌跡板設定", .japanese: "トラックパッド設定を開く", .korean: "트랙패드 설정 열기",
            .english: "Open Trackpad Settings", .french: "Ouvrir les réglages du trackpad", .german: "Trackpad-Einstellungen öffnen", .arabic: "فتح إعدادات لوحة التعقب"
        ],
        .layoutDescription: [
            .simplifiedChinese: "LaunchSpace 在所有屏幕上保持 7 列、5 行；图标和间距会自动适应屏幕。", .traditionalChinese: "LaunchSpace 在所有螢幕上維持 7 欄、5 列；圖示和間距會自動適應螢幕。", .japanese: "LaunchSpace はすべての画面で 7 列×5 行を維持し、アイコンと間隔を自動調整します。", .korean: "LaunchSpace는 모든 화면에서 7열×5행을 유지하며 아이콘과 간격을 자동 조절합니다.",
            .english: "LaunchSpace keeps a 7-column, 5-row grid on every display and adapts icon size and spacing automatically.", .french: "LaunchSpace conserve une grille de 7 colonnes sur 5 lignes et adapte automatiquement les icônes et l’espacement.", .german: "LaunchSpace verwendet auf jedem Bildschirm ein Raster mit 7 Spalten und 5 Zeilen und passt Symbolgröße und Abstände automatisch an.", .arabic: "يحافظ LaunchSpace على شبكة من 7 أعمدة و5 صفوف على كل شاشة ويضبط حجم الأيقونات والمسافات تلقائيًا."
        ],
        .layoutFixedGrid: [
            .simplifiedChinese: "固定网格：7 × 5", .traditionalChinese: "固定網格：7 × 5", .japanese: "固定グリッド：7 × 5", .korean: "고정 그리드: 7 × 5",
            .english: "Fixed Grid: 7 × 5", .french: "Grille fixe : 7 × 5", .german: "Festes Raster: 7 × 5", .arabic: "شبكة ثابتة: 7 × 5"
        ],
        .refreshApplications: [
            .simplifiedChinese: "重新扫描应用", .traditionalChinese: "重新掃描 App", .japanese: "アプリを再スキャン", .korean: "앱 다시 스캔",
            .english: "Rescan Applications", .french: "Analyser à nouveau les applications", .german: "Apps erneut scannen", .arabic: "إعادة فحص التطبيقات"
        ],
        .resetLayout: [
            .simplifiedChinese: "恢复默认布局", .traditionalChinese: "回復預設佈局", .japanese: "レイアウトをリセット", .korean: "기본 레이아웃 복원",
            .english: "Restore Default Layout", .french: "Rétablir la disposition", .german: "Standardlayout wiederherstellen", .arabic: "استعادة التخطيط الافتراضي"
        ],
        .resetLayoutTitle: [
            .simplifiedChinese: "恢复默认布局？", .traditionalChinese: "回復預設佈局？", .japanese: "レイアウトをリセットしますか？", .korean: "기본 레이아웃으로 복원할까요?",
            .english: "Restore Default Layout?", .french: "Rétablir la disposition ?", .german: "Standardlayout wiederherstellen?", .arabic: "استعادة التخطيط الافتراضي؟"
        ],
        .resetLayoutMessage: [
            .simplifiedChinese: "页面顺序、文件夹、隐藏项目和自定义位置都会被重新生成。此操作不会卸载任何应用。", .traditionalChinese: "頁面順序、資料夾、隱藏項目和自訂位置都會重新產生。此操作不會解除安裝任何 App。", .japanese: "ページ順、フォルダ、非表示項目、カスタム位置が再生成されます。アプリは削除されません。", .korean: "페이지 순서, 폴더, 숨긴 항목 및 사용자 지정 위치가 다시 생성됩니다. 앱은 제거되지 않습니다.",
            .english: "Page order, folders, hidden items, and custom positions will be regenerated. No applications are uninstalled.", .french: "L’ordre des pages, les dossiers, les éléments masqués et les positions seront régénérés. Aucune application ne sera désinstallée.", .german: "Seitenfolge, Ordner, ausgeblendete Elemente und eigene Positionen werden neu erstellt. Es werden keine Apps deinstalliert.", .arabic: "ستتم إعادة إنشاء ترتيب الصفحات والمجلدات والعناصر المخفية والمواضع المخصصة. لن تتم إزالة أي تطبيق."
        ],
        .revealLayoutFile: [
            .simplifiedChinese: "在访达中显示布局文件", .traditionalChinese: "在 Finder 中顯示佈局檔案", .japanese: "Finder でレイアウトファイルを表示", .korean: "Finder에서 레이아웃 파일 보기",
            .english: "Show Layout File in Finder", .french: "Afficher le fichier dans le Finder", .german: "Layoutdatei im Finder zeigen", .arabic: "إظهار ملف التخطيط في Finder"
        ],
        .exportLayout: [
            .simplifiedChinese: "导出布局…", .traditionalChinese: "匯出佈局…", .japanese: "レイアウトを書き出す…", .korean: "레이아웃 내보내기…",
            .english: "Export Layout…", .french: "Exporter la disposition…", .german: "Layout exportieren…", .arabic: "تصدير التخطيط…"
        ],
        .importLayout: [
            .simplifiedChinese: "导入布局…", .traditionalChinese: "匯入佈局…", .japanese: "レイアウトを読み込む…", .korean: "레이아웃 가져오기…",
            .english: "Import Layout…", .french: "Importer une disposition…", .german: "Layout importieren…", .arabic: "استيراد التخطيط…"
        ],
        .operationComplete: [
            .simplifiedChinese: "操作已完成", .traditionalChinese: "操作已完成", .japanese: "操作が完了しました", .korean: "작업 완료",
            .english: "Operation completed", .french: "Opération terminée", .german: "Vorgang abgeschlossen", .arabic: "اكتملت العملية"
        ],
        .applicationVersion: [
            .simplifiedChinese: "版本", .traditionalChinese: "版本", .japanese: "バージョン", .korean: "버전",
            .english: "Version", .french: "Version", .german: "Version", .arabic: "الإصدار"
        ],
        .dataLocation: [
            .simplifiedChinese: "布局数据", .traditionalChinese: "佈局資料", .japanese: "レイアウトデータ", .korean: "레이아웃 데이터",
            .english: "Layout Data", .french: "Données de disposition", .german: "Layoutdaten", .arabic: "بيانات التخطيط"
        ],
        .openOrbitPad: [
            .simplifiedChinese: "打开 LaunchSpace", .traditionalChinese: "打開 LaunchSpace", .japanese: "LaunchSpace を開く", .korean: "LaunchSpace 열기",
            .english: "Open LaunchSpace", .french: "Ouvrir LaunchSpace", .german: "LaunchSpace öffnen", .arabic: "فتح LaunchSpace"
        ],
        .quit: [
            .simplifiedChinese: "退出", .traditionalChinese: "結束", .japanese: "終了", .korean: "종료",
            .english: "Quit", .french: "Quitter", .german: "Beenden", .arabic: "إنهاء"
        ],
        .search: [
            .simplifiedChinese: "搜索", .traditionalChinese: "搜尋", .japanese: "検索", .korean: "검색",
            .english: "Search", .french: "Rechercher", .german: "Suchen", .arabic: "بحث"
        ],
        .searchHint: [
            .simplifiedChinese: "输入以筛选应用", .traditionalChinese: "輸入以篩選 App", .japanese: "入力してアプリを絞り込みます", .korean: "입력하여 앱 필터링",
            .english: "Type to filter apps", .french: "Saisissez du texte pour filtrer les apps", .german: "Tippe, um Apps zu filtern", .arabic: "اكتب لتصفية التطبيقات"
        ],
        .open: [
            .simplifiedChinese: "打开", .traditionalChinese: "打開", .japanese: "開く", .korean: "열기",
            .english: "Open", .french: "Ouvrir", .german: "Öffnen", .arabic: "فتح"
        ],
        .showInFinder: [
            .simplifiedChinese: "在 Finder 中显示", .traditionalChinese: "在 Finder 中顯示", .japanese: "Finder に表示", .korean: "Finder에서 보기",
            .english: "Show in Finder", .french: "Afficher dans le Finder", .german: "Im Finder anzeigen", .arabic: "إظهار في Finder"
        ],
        .removeFromOrbitPad: [
            .simplifiedChinese: "从 LaunchSpace 移除", .traditionalChinese: "從 LaunchSpace 移除", .japanese: "LaunchSpace から削除", .korean: "LaunchSpace에서 제거",
            .english: "Remove from LaunchSpace", .french: "Retirer de LaunchSpace", .german: "Aus LaunchSpace entfernen", .arabic: "إزالة من LaunchSpace"
        ],
        .rearrange: [
            .simplifiedChinese: "重新排列", .traditionalChinese: "重新排列", .japanese: "並べ替え", .korean: "재정렬",
            .english: "Rearrange", .french: "Réorganiser", .german: "Neu anordnen", .arabic: "إعادة الترتيب"
        ],
        .folderPlaceholder: [
            .simplifiedChinese: "文件夹", .traditionalChinese: "資料夾", .japanese: "フォルダ", .korean: "폴더",
            .english: "Folder", .french: "Dossier", .german: "Ordner", .arabic: "مجلد"
        ],
        .folderAccessibility: [
            .simplifiedChinese: "文件夹 %@，包含 %d 个应用", .traditionalChinese: "資料夾 %@，包含 %d 個 App", .japanese: "フォルダ %@、%d 個のアプリ", .korean: "폴더 %@, 앱 %d개",
            .english: "Folder %@, %d apps", .french: "Dossier %@, %d apps", .german: "Ordner %@, %d Apps", .arabic: "المجلد %@، %d تطبيقات"
        ],
        .folderHint: [
            .simplifiedChinese: "点击打开文件夹", .traditionalChinese: "按一下以打開資料夾", .japanese: "クリックしてフォルダを開きます", .korean: "클릭하여 폴더 열기",
            .english: "Click to open folder", .french: "Cliquez pour ouvrir le dossier", .german: "Klicken, um den Ordner zu öffnen", .arabic: "انقر لفتح المجلد"
        ],
        .appHint: [
            .simplifiedChinese: "点击启动 %@", .traditionalChinese: "按一下以啟動 %@", .japanese: "クリックして %@ を起動します", .korean: "클릭하여 %@ 실행",
            .english: "Click to launch %@", .french: "Cliquez pour lancer %@", .german: "Klicken, um %@ zu starten", .arabic: "انقر لتشغيل %@"
        ],
        .pageAccessibility: [
            .simplifiedChinese: "第 %d 页，共 %d 页", .traditionalChinese: "第 %d 頁，共 %d 頁", .japanese: "%d / %d ページ", .korean: "%d/%d페이지",
            .english: "Page %d of %d", .french: "Page %d sur %d", .german: "Seite %d von %d", .arabic: "الصفحة %d من %d"
        ],
        .gridItemAccessibility: [
            .simplifiedChinese: "第 %d 项，第 %d 页", .traditionalChinese: "第 %d 項，第 %d 頁", .japanese: "%2$d ページの項目 %1$d", .korean: "%2$d페이지의 항목 %1$d",
            .english: "Item %d on page %d", .french: "Élément %d sur la page %d", .german: "Element %d auf Seite %d", .arabic: "العنصر %d في الصفحة %d"
        ],
        .moveToTrashTitle: [
            .simplifiedChinese: "移到废纸篓？", .traditionalChinese: "移到垃圾桶？", .japanese: "ゴミ箱に入れますか？", .korean: "휴지통으로 이동할까요?",
            .english: "Move to Trash?", .french: "Placer dans la corbeille ?", .german: "In den Papierkorb bewegen?", .arabic: "نقل إلى سلة المهملات؟"
        ],
        .moveToTrash: [
            .simplifiedChinese: "移到废纸篓", .traditionalChinese: "移到垃圾桶", .japanese: "ゴミ箱に入れる", .korean: "휴지통으로 이동",
            .english: "Move to Trash", .french: "Placer dans la corbeille", .german: "In den Papierkorb bewegen", .arabic: "نقل إلى سلة المهملات"
        ],
        .cancel: [
            .simplifiedChinese: "取消", .traditionalChinese: "取消", .japanese: "キャンセル", .korean: "취소",
            .english: "Cancel", .french: "Annuler", .german: "Abbrechen", .arabic: "إلغاء"
        ],
        .moveToTrashMessage: [
            .simplifiedChinese: "这会从磁盘移除 %@。系统应用不能删除。", .traditionalChinese: "這會從磁碟移除 %@。系統 App 不能刪除。", .japanese: "%@ をディスクから削除します。システムアプリは削除できません。", .korean: "%@을(를) 디스크에서 제거합니다. 시스템 앱은 삭제할 수 없습니다.",
            .english: "This removes %@ from disk. System apps cannot be deleted.", .french: "Cela retire %@ du disque. Les apps système ne peuvent pas être supprimées.", .german: "Dadurch wird %@ vom Laufwerk entfernt. System-Apps können nicht gelöscht werden.", .arabic: "سيؤدي هذا إلى إزالة %@ من القرص. لا يمكن حذف تطبيقات النظام."
        ],
        .unableToMoveToTrash: [
            .simplifiedChinese: "无法移到废纸篓", .traditionalChinese: "無法移到垃圾桶", .japanese: "ゴミ箱に入れられません", .korean: "휴지통으로 이동할 수 없음",
            .english: "Unable to Move to Trash", .french: "Impossible de placer dans la corbeille", .german: "Konnte nicht in den Papierkorb bewegt werden", .arabic: "تعذر النقل إلى سلة المهملات"
        ],
        .ok: [
            .simplifiedChinese: "好", .traditionalChinese: "好", .japanese: "OK", .korean: "확인",
            .english: "OK", .french: "OK", .german: "OK", .arabic: "حسنًا"
        ]
    ]
}
