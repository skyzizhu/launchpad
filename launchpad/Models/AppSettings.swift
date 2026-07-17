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
        case f4
        case f5
        case f6
        case optionSpace
        case controlSpace
        case commandOptionSpace

        var id: String { rawValue }

        var hotkey: Hotkey? {
            switch self {
            case .none:
                return nil
            case .f4:
                return .defaultF4
            case .f5:
                return Hotkey(keyCode: 0x60, modifiers: 0)
            case .f6:
                return Hotkey(keyCode: 0x61, modifiers: 0)
            case .optionSpace:
                return Hotkey(keyCode: 0x31, modifiers: 0x0800)
            case .controlSpace:
                return Hotkey(keyCode: 0x31, modifiers: 0x1000)
            case .commandOptionSpace:
                return Hotkey(keyCode: 0x31, modifiers: 0x0100 | 0x0800)
            }
        }

        var displayName: String {
            switch self {
            case .none: return "无"
            case .f4: return "F4"
            case .f5: return "F5"
            case .f6: return "F6"
            case .optionSpace: return "⌥ Space"
            case .controlSpace: return "⌃ Space"
            case .commandOptionSpace: return "⌘⌥ Space"
            }
        }
    }

    enum TextKey: String, CaseIterable {
        case settings
        case settingsTitle
        case settingsSubtitle
        case theme
        case themeSystem
        case themeLight
        case themeDark
        case language
        case languageSystem
        case launchAtLogin
        case hotkey
        case hotkeyNone
        case keyboardAndTrackpad
        case inputMonitoring
        case accessibility
        case permissionGranted
        case permissionRequired
        case grantPermission
        case openAccessibilitySettings
        case openKeyboardSettings
        case trackpadGesture
        case trackpadOff
        case trackpadThreeFingerTap
        case trackpadFourFingerTap
        case trackpadFourFingerPinch
        case trackpadReady
        case trackpadUnavailable
        case trackpadPrivateAPIHint
        case gestureConflictHint
        case openTrackpadSettings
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
            guard !isApplyingLaunchAtLoginState else { return }
            UserDefaults.standard.set(launchAtLogin, forKey: Self.launchAtLoginKey)
            applyLaunchAtLogin()
        }
    }

    @Published var hotkeyPreset: HotkeyPreset {
        didSet {
            UserDefaults.standard.set(hotkeyPreset.rawValue, forKey: Self.hotkeyKey)
            HotkeyService.shared.update(hotkeyPreset.hotkey)
            refreshGlobalShortcutPermissions()
        }
    }

    @Published var trackpadGesture: TrackpadGesturePreset {
        didSet {
            UserDefaults.standard.set(trackpadGesture.rawValue, forKey: Self.trackpadGestureKey)
            TrackpadGestureService.shared.update(trackpadGesture)
        }
    }

    @Published private(set) var inputMonitoringPermission: HotkeyService.PermissionState = .required
    @Published private(set) var accessibilityPermission: HotkeyService.PermissionState = .required
    @Published private(set) var trackpadServiceStatus: TrackpadGestureService.Status = .disabled

    private static let themeKey = "OrbitPad.settings.theme"
    private static let languageKey = "OrbitPad.settings.language"
    private static let launchAtLoginKey = "OrbitPad.settings.launchAtLogin"
    private static let hotkeyKey = "OrbitPad.settings.hotkey"
    private static let trackpadGestureKey = "OrbitPad.settings.trackpadGesture"
    static let defaultLanguage: Language = .system
    private var isApplyingLaunchAtLoginState = false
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
        hotkeyPreset = storedHotkey.flatMap(HotkeyPreset.init(rawValue:)) ?? .none

        let storedTrackpadGesture = UserDefaults.standard.string(forKey: Self.trackpadGestureKey)
        trackpadGesture = storedTrackpadGesture.flatMap(TrackpadGesturePreset.init(rawValue:)) ?? .disabled
        inputMonitoringPermission = HotkeyService.shared.permissionState
        accessibilityPermission = HotkeyService.shared.accessibilityPermissionState

        if UserDefaults.standard.object(forKey: Self.launchAtLoginKey) == nil {
            launchAtLogin = true
            UserDefaults.standard.set(true, forKey: Self.launchAtLoginKey)
            applyLaunchAtLogin()
        } else {
            launchAtLogin = Self.isLaunchAtLoginEnabled()
        }

        NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)
            .sink { [weak self] _ in
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.language == .system else { return }
                    let nextLanguage = Language.systemPreferred
                    guard self.systemLanguage != nextLanguage else { return }
                    self.systemLanguage = nextLanguage
                }
            }
            .store(in: &cancellables)
    }

    func applyLaunchAtLogin() {
        do {
            if launchAtLogin {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            setLaunchAtLoginWithoutApplying(Self.isLaunchAtLoginEnabled())
        }
    }

    func refreshLaunchAtLoginStatus() {
        setLaunchAtLoginWithoutApplying(Self.isLaunchAtLoginEnabled())
    }

    func refreshGlobalShortcutPermissions(rebuildEventTap: Bool = false) {
        inputMonitoringPermission = HotkeyService.shared.permissionState
        accessibilityPermission = HotkeyService.shared.accessibilityPermissionState
        if rebuildEventTap {
            HotkeyService.shared.refreshPermissions()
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

    private static func isLaunchAtLoginEnabled() -> Bool {
        SMAppService.mainApp.status == .enabled
    }

    private func setLaunchAtLoginWithoutApplying(_ enabled: Bool) {
        isApplyingLaunchAtLoginState = true
        launchAtLogin = enabled
        UserDefaults.standard.set(enabled, forKey: Self.launchAtLoginKey)
        isApplyingLaunchAtLoginState = false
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
        hotkeyPreset == .none ? text(.hotkeyNone) : hotkeyPreset.displayName
    }

    func title(for gesture: TrackpadGesturePreset) -> String {
        switch gesture {
        case .disabled: return text(.trackpadOff)
        case .threeFingerTap: return text(.trackpadThreeFingerTap)
        case .fourFingerTap: return text(.trackpadFourFingerTap)
        case .fourFingerPinch: return text(.trackpadFourFingerPinch)
        }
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

    func format(_ key: TextKey, _ values: CVarArg...) -> String {
        String(format: text(key), locale: locale, arguments: values)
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
            .simplifiedChinese: "OrbitPad 设置", .traditionalChinese: "OrbitPad 設定", .japanese: "OrbitPad 設定", .korean: "OrbitPad 설정",
            .english: "OrbitPad Settings", .french: "Réglages OrbitPad", .german: "OrbitPad Einstellungen", .arabic: "إعدادات OrbitPad"
        ],
        .settingsSubtitle: [
            .simplifiedChinese: "调整 OrbitPad 的显示偏好。", .traditionalChinese: "調整 OrbitPad 的顯示偏好。", .japanese: "OrbitPad の表示設定を調整します。", .korean: "OrbitPad의 표시 환경설정을 조정합니다.",
            .english: "Adjust OrbitPad display preferences.", .french: "Ajustez les préférences d’affichage d’OrbitPad.", .german: "Passe die Anzeigeeinstellungen von OrbitPad an.", .arabic: "اضبط تفضيلات عرض OrbitPad."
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
        .hotkey: [
            .simplifiedChinese: "快捷键", .traditionalChinese: "快捷鍵", .japanese: "ショートカット", .korean: "단축키",
            .english: "Shortcut", .french: "Raccourci", .german: "Kurzbefehl", .arabic: "اختصار لوحة المفاتيح"
        ],
        .hotkeyNone: [
            .simplifiedChinese: "无", .traditionalChinese: "無", .japanese: "なし", .korean: "없음",
            .english: "None", .french: "Aucun", .german: "Keine", .arabic: "بدون"
        ],
        .keyboardAndTrackpad: [
            .simplifiedChinese: "键盘与触控板", .traditionalChinese: "鍵盤與觸控式軌跡板", .japanese: "キーボードとトラックパッド", .korean: "키보드 및 트랙패드",
            .english: "Keyboard & Trackpad", .french: "Clavier et trackpad", .german: "Tastatur & Trackpad", .arabic: "لوحة المفاتيح ولوحة التعقب"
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
        .trackpadThreeFingerTap: [
            .simplifiedChinese: "三指轻点", .traditionalChinese: "三指輕點", .japanese: "3本指タップ", .korean: "세 손가락 탭",
            .english: "Three-Finger Tap", .french: "Toucher à trois doigts", .german: "Tippen mit drei Fingern", .arabic: "نقرة بثلاثة أصابع"
        ],
        .trackpadFourFingerTap: [
            .simplifiedChinese: "四指轻点", .traditionalChinese: "四指輕點", .japanese: "4本指タップ", .korean: "네 손가락 탭",
            .english: "Four-Finger Tap", .french: "Toucher à quatre doigts", .german: "Tippen mit vier Fingern", .arabic: "نقرة بأربعة أصابع"
        ],
        .trackpadFourFingerPinch: [
            .simplifiedChinese: "拇指与三指捏合/展开", .traditionalChinese: "拇指與三指捏合/展開", .japanese: "親指と3本指でピンチ", .korean: "엄지와 세 손가락 오므리기/펼치기",
            .english: "Thumb + Three-Finger Pinch", .french: "Pincer avec le pouce et trois doigts", .german: "Daumen + Drei-Finger-Pinch", .arabic: "ضم الإبهام وثلاثة أصابع"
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
            .simplifiedChinese: "若系统同时响应，请关闭系统“应用”“调度中心”或三指拖移手势。", .traditionalChinese: "若系統同時回應，請關閉系統「App」「指揮中心」或三指拖移手勢。", .japanese: "システムも反応する場合は、Apps、Mission Control、または3本指ドラッグを無効にしてください。", .korean: "macOS도 반응하면 앱, Mission Control 또는 세 손가락 드래그 제스처를 비활성화하십시오.",
            .english: "If macOS also responds, disable its Apps, Mission Control, or three-finger drag gesture.", .french: "Si macOS réagit aussi, désactivez Apps, Mission Control ou le glissement à trois doigts.", .german: "Wenn macOS ebenfalls reagiert, deaktiviere Apps, Mission Control oder Drei-Finger-Bewegen.", .arabic: "إذا استجاب macOS أيضًا، فعطّل إيماءة التطبيقات أو Mission Control أو السحب بثلاثة أصابع."
        ],
        .openTrackpadSettings: [
            .simplifiedChinese: "打开触控板设置", .traditionalChinese: "打開觸控式軌跡板設定", .japanese: "トラックパッド設定を開く", .korean: "트랙패드 설정 열기",
            .english: "Open Trackpad Settings", .french: "Ouvrir les réglages du trackpad", .german: "Trackpad-Einstellungen öffnen", .arabic: "فتح إعدادات لوحة التعقب"
        ],
        .openOrbitPad: [
            .simplifiedChinese: "打开 OrbitPad", .traditionalChinese: "打開 OrbitPad", .japanese: "OrbitPad を開く", .korean: "OrbitPad 열기",
            .english: "Open OrbitPad", .french: "Ouvrir OrbitPad", .german: "OrbitPad öffnen", .arabic: "فتح OrbitPad"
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
            .simplifiedChinese: "从 OrbitPad 移除", .traditionalChinese: "從 OrbitPad 移除", .japanese: "OrbitPad から削除", .korean: "OrbitPad에서 제거",
            .english: "Remove from OrbitPad", .french: "Retirer d’OrbitPad", .german: "Aus OrbitPad entfernen", .arabic: "إزالة من OrbitPad"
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
