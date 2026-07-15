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
    }

    enum Language: String, CaseIterable, Identifiable {
        case simplifiedChinese
        case traditionalChinese
        case japanese
        case chinese
        case english
        case french
        case german
        case arabic

        var id: String { rawValue }
        var isRightToLeft: Bool { self == .arabic }

        var localeIdentifier: String {
            switch self {
            case .simplifiedChinese: return "zh-Hans"
            case .traditionalChinese: return "zh-Hant"
            case .japanese: return "ja"
            case .chinese: return "zh"
            case .english: return "en"
            case .french: return "fr"
            case .german: return "de"
            case .arabic: return "ar"
            }
        }

        var title: String {
            switch self {
            case .simplifiedChinese: return "中文简体"
            case .traditionalChinese: return "繁体"
            case .japanese: return "日语"
            case .chinese: return "汉语"
            case .english: return "英语"
            case .french: return "法语"
            case .german: return "德语"
            case .arabic: return "阿拉伯语"
            }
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

    enum TextKey: String {
        case settings
        case settingsTitle
        case settingsSubtitle
        case theme
        case themeSystem
        case themeLight
        case themeDark
        case language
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
            applyTheme()
        }
    }

    @Published var language: Language {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: Self.languageKey)
        }
    }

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
    private var isApplyingLaunchAtLoginState = false

    init() {
        let storedTheme = UserDefaults.standard.string(forKey: Self.themeKey)
        theme = storedTheme.flatMap(Theme.init(rawValue:)) ?? .system

        let storedLanguage = UserDefaults.standard.string(forKey: Self.languageKey)
        language = storedLanguage.flatMap(Language.init(rawValue:)) ?? .simplifiedChinese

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

        applyTheme()
    }

    func applyTheme() {
        // Keep system chrome such as status-bar menus native. Individual
        // windows opt into the selected theme via `preferredColorScheme` or
        // their own `appearance`.
        NSApp.appearance = nil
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
        language.isRightToLeft ? .rightToLeft : .leftToRight
    }

    func title(for theme: Theme) -> String {
        switch theme {
        case .system: return text(.themeSystem)
        case .light: return text(.themeLight)
        case .dark: return text(.themeDark)
        }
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
        Self.localized[key]?[language] ?? Self.localized[key]?[.english] ?? key.rawValue
    }

    static func currentText(_ key: TextKey) -> String {
        let stored = UserDefaults.standard.string(forKey: languageKey)
        let language = stored.flatMap(Language.init(rawValue:)) ?? .simplifiedChinese
        return localized[key]?[language] ?? localized[key]?[.english] ?? key.rawValue
    }

    func format(_ key: TextKey, _ values: CVarArg...) -> String {
        String(format: text(key), locale: Locale(identifier: language.localeIdentifier), arguments: values)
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
            .simplifiedChinese: "设置", .traditionalChinese: "設定", .japanese: "設定", .chinese: "设置",
            .english: "Settings", .french: "Réglages", .german: "Einstellungen", .arabic: "الإعدادات"
        ],
        .settingsTitle: [
            .simplifiedChinese: "OrbitPad 设置", .traditionalChinese: "OrbitPad 設定", .japanese: "OrbitPad 設定", .chinese: "OrbitPad 设置",
            .english: "OrbitPad Settings", .french: "Réglages OrbitPad", .german: "OrbitPad Einstellungen", .arabic: "إعدادات OrbitPad"
        ],
        .settingsSubtitle: [
            .simplifiedChinese: "调整 OrbitPad 的显示偏好。", .traditionalChinese: "調整 OrbitPad 的顯示偏好。", .japanese: "OrbitPad の表示設定を調整します。", .chinese: "调整 OrbitPad 的显示偏好。",
            .english: "Adjust OrbitPad display preferences.", .french: "Ajustez les préférences d’affichage d’OrbitPad.", .german: "Passe die Anzeigeeinstellungen von OrbitPad an.", .arabic: "اضبط تفضيلات عرض OrbitPad."
        ],
        .theme: [
            .simplifiedChinese: "主题", .traditionalChinese: "主題", .japanese: "テーマ", .chinese: "主题",
            .english: "Theme", .french: "Thème", .german: "Design", .arabic: "السمة"
        ],
        .themeSystem: [
            .simplifiedChinese: "跟随系统", .traditionalChinese: "跟隨系統", .japanese: "システム設定", .chinese: "跟随系统",
            .english: "System", .french: "Système", .german: "System", .arabic: "النظام"
        ],
        .themeLight: [
            .simplifiedChinese: "浅色", .traditionalChinese: "淺色", .japanese: "ライト", .chinese: "浅色",
            .english: "Light", .french: "Clair", .german: "Hell", .arabic: "فاتح"
        ],
        .themeDark: [
            .simplifiedChinese: "深色", .traditionalChinese: "深色", .japanese: "ダーク", .chinese: "深色",
            .english: "Dark", .french: "Sombre", .german: "Dunkel", .arabic: "داكن"
        ],
        .language: [
            .simplifiedChinese: "语言", .traditionalChinese: "語言", .japanese: "言語", .chinese: "语言",
            .english: "Language", .french: "Langue", .german: "Sprache", .arabic: "اللغة"
        ],
        .launchAtLogin: [
            .simplifiedChinese: "开机启动", .traditionalChinese: "登入時啟動", .japanese: "ログイン時に起動", .chinese: "开机启动",
            .english: "Launch at Login", .french: "Lancer à l’ouverture de session", .german: "Beim Anmelden starten", .arabic: "التشغيل عند تسجيل الدخول"
        ],
        .hotkey: [
            .simplifiedChinese: "快捷键", .traditionalChinese: "快捷鍵", .japanese: "ショートカット", .chinese: "快捷键",
            .english: "Shortcut", .french: "Raccourci", .german: "Kurzbefehl", .arabic: "اختصار لوحة المفاتيح"
        ],
        .hotkeyNone: [
            .simplifiedChinese: "无", .traditionalChinese: "無", .japanese: "なし", .chinese: "无",
            .english: "None", .french: "Aucun", .german: "Keine", .arabic: "بدون"
        ],
        .keyboardAndTrackpad: [
            .simplifiedChinese: "键盘与触控板", .traditionalChinese: "鍵盤與觸控式軌跡板", .japanese: "キーボードとトラックパッド", .chinese: "键盘与触控板",
            .english: "Keyboard & Trackpad", .french: "Clavier et trackpad", .german: "Tastatur & Trackpad", .arabic: "لوحة المفاتيح ولوحة التعقب"
        ],
        .inputMonitoring: [
            .simplifiedChinese: "输入监控", .traditionalChinese: "輸入監控", .japanese: "入力監視", .chinese: "输入监控",
            .english: "Input Monitoring", .french: "Surveillance de l’entrée", .german: "Eingabeüberwachung", .arabic: "مراقبة الإدخال"
        ],
        .accessibility: [
            .simplifiedChinese: "辅助功能", .traditionalChinese: "輔助使用", .japanese: "アクセシビリティ", .chinese: "辅助功能",
            .english: "Accessibility", .french: "Accessibilité", .german: "Bedienungshilfen", .arabic: "تسهيلات الاستخدام"
        ],
        .permissionGranted: [
            .simplifiedChinese: "已授权", .traditionalChinese: "已授權", .japanese: "許可済み", .chinese: "已授权",
            .english: "Allowed", .french: "Autorisé", .german: "Erlaubt", .arabic: "مسموح"
        ],
        .permissionRequired: [
            .simplifiedChinese: "未授权", .traditionalChinese: "未授權", .japanese: "未許可", .chinese: "未授权",
            .english: "Not Allowed", .french: "Non autorisé", .german: "Nicht erlaubt", .arabic: "غير مسموح"
        ],
        .grantPermission: [
            .simplifiedChinese: "授权", .traditionalChinese: "授權", .japanese: "許可", .chinese: "授权",
            .english: "Allow", .french: "Autoriser", .german: "Erlauben", .arabic: "سماح"
        ],
        .openAccessibilitySettings: [
            .simplifiedChinese: "打开辅助功能设置", .traditionalChinese: "打開輔助使用設定", .japanese: "アクセシビリティ設定を開く", .chinese: "打开辅助功能设置",
            .english: "Open Accessibility Settings", .french: "Ouvrir les réglages d’accessibilité", .german: "Bedienungshilfen öffnen", .arabic: "فتح إعدادات تسهيلات الاستخدام"
        ],
        .openKeyboardSettings: [
            .simplifiedChinese: "打开键盘设置", .traditionalChinese: "打開鍵盤設定", .japanese: "キーボード設定を開く", .chinese: "打开键盘设置",
            .english: "Open Keyboard Settings", .french: "Ouvrir les réglages du clavier", .german: "Tastatureinstellungen öffnen", .arabic: "فتح إعدادات لوحة المفاتيح"
        ],
        .trackpadGesture: [
            .simplifiedChinese: "触控板手势", .traditionalChinese: "觸控式軌跡板手勢", .japanese: "トラックパッドジェスチャ", .chinese: "触控板手势",
            .english: "Trackpad Gesture", .french: "Geste du trackpad", .german: "Trackpad-Geste", .arabic: "إيماءة لوحة التعقب"
        ],
        .trackpadOff: [
            .simplifiedChinese: "关闭", .traditionalChinese: "關閉", .japanese: "オフ", .chinese: "关闭",
            .english: "Off", .french: "Désactivé", .german: "Aus", .arabic: "إيقاف"
        ],
        .trackpadThreeFingerTap: [
            .simplifiedChinese: "三指轻点", .traditionalChinese: "三指輕點", .japanese: "3本指タップ", .chinese: "三指轻点",
            .english: "Three-Finger Tap", .french: "Toucher à trois doigts", .german: "Tippen mit drei Fingern", .arabic: "نقرة بثلاثة أصابع"
        ],
        .trackpadFourFingerTap: [
            .simplifiedChinese: "四指轻点", .traditionalChinese: "四指輕點", .japanese: "4本指タップ", .chinese: "四指轻点",
            .english: "Four-Finger Tap", .french: "Toucher à quatre doigts", .german: "Tippen mit vier Fingern", .arabic: "نقرة بأربعة أصابع"
        ],
        .trackpadFourFingerPinch: [
            .simplifiedChinese: "拇指与三指捏合/展开", .traditionalChinese: "拇指與三指捏合/展開", .japanese: "親指と3本指でピンチ", .chinese: "拇指与三指捏合/展开",
            .english: "Thumb + Three-Finger Pinch", .french: "Pincer avec le pouce et trois doigts", .german: "Daumen + Drei-Finger-Pinch", .arabic: "ضم الإبهام وثلاثة أصابع"
        ],
        .trackpadReady: [
            .simplifiedChinese: "手势监听已启用", .traditionalChinese: "手勢監聽已啟用", .japanese: "ジェスチャ監視は有効です", .chinese: "手势监听已启用",
            .english: "Gesture monitoring is active", .french: "La détection des gestes est active", .german: "Gestenerkennung ist aktiv", .arabic: "مراقبة الإيماءات نشطة"
        ],
        .trackpadUnavailable: [
            .simplifiedChinese: "当前设备或系统不支持全局触控板手势", .traditionalChinese: "目前裝置或系統不支援全域觸控式軌跡板手勢", .japanese: "このデバイスまたはシステムでは利用できません", .chinese: "当前设备或系统不支持全局触控板手势",
            .english: "Global trackpad gestures are unavailable on this device", .french: "Les gestes globaux du trackpad ne sont pas disponibles", .german: "Globale Trackpad-Gesten sind nicht verfügbar", .arabic: "إيماءات لوحة التعقب العامة غير متاحة"
        ],
        .trackpadPrivateAPIHint: [
            .simplifiedChinese: "该功能使用系统未公开的触控板接口；系统升级后可能需要重新适配。", .traditionalChinese: "此功能使用系統未公開的觸控式軌跡板介面；系統升級後可能需要重新調整。", .japanese: "この機能は非公開のトラックパッドインターフェイスを使用します。OS更新後に再調整が必要な場合があります。", .chinese: "该功能使用系统未公开的触控板接口；系统升级后可能需要重新适配。",
            .english: "This feature uses an undocumented trackpad interface and may require updates after a macOS upgrade.", .french: "Cette fonction utilise une interface de trackpad non documentée et peut nécessiter une mise à jour après macOS.", .german: "Diese Funktion verwendet eine undokumentierte Trackpad-Schnittstelle und muss nach macOS-Updates möglicherweise angepasst werden.", .arabic: "تستخدم هذه الميزة واجهة غير موثقة وقد تحتاج إلى تحديث بعد ترقية macOS."
        ],
        .gestureConflictHint: [
            .simplifiedChinese: "若系统同时响应，请关闭系统“应用”“调度中心”或三指拖移手势。", .traditionalChinese: "若系統同時回應，請關閉系統「App」「指揮中心」或三指拖移手勢。", .japanese: "システムも反応する場合は、Apps、Mission Control、または3本指ドラッグを無効にしてください。", .chinese: "若系统同时响应，请关闭系统“应用”“调度中心”或三指拖移手势。",
            .english: "If macOS also responds, disable its Apps, Mission Control, or three-finger drag gesture.", .french: "Si macOS réagit aussi, désactivez Apps, Mission Control ou le glissement à trois doigts.", .german: "Wenn macOS ebenfalls reagiert, deaktiviere Apps, Mission Control oder Drei-Finger-Bewegen.", .arabic: "إذا استجاب macOS أيضًا، فعطّل إيماءة التطبيقات أو Mission Control أو السحب بثلاثة أصابع."
        ],
        .openTrackpadSettings: [
            .simplifiedChinese: "打开触控板设置", .traditionalChinese: "打開觸控式軌跡板設定", .japanese: "トラックパッド設定を開く", .chinese: "打开触控板设置",
            .english: "Open Trackpad Settings", .french: "Ouvrir les réglages du trackpad", .german: "Trackpad-Einstellungen öffnen", .arabic: "فتح إعدادات لوحة التعقب"
        ],
        .openOrbitPad: [
            .simplifiedChinese: "打开 OrbitPad", .traditionalChinese: "打開 OrbitPad", .japanese: "OrbitPad を開く", .chinese: "打开 OrbitPad",
            .english: "Open OrbitPad", .french: "Ouvrir OrbitPad", .german: "OrbitPad öffnen", .arabic: "فتح OrbitPad"
        ],
        .quit: [
            .simplifiedChinese: "退出", .traditionalChinese: "結束", .japanese: "終了", .chinese: "退出",
            .english: "Quit", .french: "Quitter", .german: "Beenden", .arabic: "إنهاء"
        ],
        .search: [
            .simplifiedChinese: "搜索", .traditionalChinese: "搜尋", .japanese: "検索", .chinese: "搜索",
            .english: "Search", .french: "Rechercher", .german: "Suchen", .arabic: "بحث"
        ],
        .searchHint: [
            .simplifiedChinese: "输入以筛选应用", .traditionalChinese: "輸入以篩選 App", .japanese: "入力してアプリを絞り込みます", .chinese: "输入以筛选应用",
            .english: "Type to filter apps", .french: "Saisissez du texte pour filtrer les apps", .german: "Tippe, um Apps zu filtern", .arabic: "اكتب لتصفية التطبيقات"
        ],
        .open: [
            .simplifiedChinese: "打开", .traditionalChinese: "打開", .japanese: "開く", .chinese: "打开",
            .english: "Open", .french: "Ouvrir", .german: "Öffnen", .arabic: "فتح"
        ],
        .showInFinder: [
            .simplifiedChinese: "在 Finder 中显示", .traditionalChinese: "在 Finder 中顯示", .japanese: "Finder に表示", .chinese: "在 Finder 中显示",
            .english: "Show in Finder", .french: "Afficher dans le Finder", .german: "Im Finder anzeigen", .arabic: "إظهار في Finder"
        ],
        .removeFromOrbitPad: [
            .simplifiedChinese: "从 OrbitPad 移除", .traditionalChinese: "從 OrbitPad 移除", .japanese: "OrbitPad から削除", .chinese: "从 OrbitPad 移除",
            .english: "Remove from OrbitPad", .french: "Retirer d’OrbitPad", .german: "Aus OrbitPad entfernen", .arabic: "إزالة من OrbitPad"
        ],
        .rearrange: [
            .simplifiedChinese: "重新排列", .traditionalChinese: "重新排列", .japanese: "並べ替え", .chinese: "重新排列",
            .english: "Rearrange", .french: "Réorganiser", .german: "Neu anordnen", .arabic: "إعادة الترتيب"
        ],
        .folderPlaceholder: [
            .simplifiedChinese: "文件夹", .traditionalChinese: "資料夾", .japanese: "フォルダ", .chinese: "文件夹",
            .english: "Folder", .french: "Dossier", .german: "Ordner", .arabic: "مجلد"
        ],
        .folderAccessibility: [
            .simplifiedChinese: "文件夹 %@，包含 %d 个应用", .traditionalChinese: "資料夾 %@，包含 %d 個 App", .japanese: "フォルダ %@、%d 個のアプリ", .chinese: "文件夹 %@，包含 %d 个应用",
            .english: "Folder %@, %d apps", .french: "Dossier %@, %d apps", .german: "Ordner %@, %d Apps", .arabic: "المجلد %@، %d تطبيقات"
        ],
        .folderHint: [
            .simplifiedChinese: "双击打开文件夹", .traditionalChinese: "按兩下以打開資料夾", .japanese: "ダブルクリックでフォルダを開きます", .chinese: "双击打开文件夹",
            .english: "Double click to open folder", .french: "Double-cliquez pour ouvrir le dossier", .german: "Doppelklicken, um den Ordner zu öffnen", .arabic: "انقر نقرًا مزدوجًا لفتح المجلد"
        ],
        .appHint: [
            .simplifiedChinese: "双击启动 %@", .traditionalChinese: "按兩下以啟動 %@", .japanese: "ダブルクリックで %@ を起動します", .chinese: "双击启动 %@",
            .english: "Double click to launch %@", .french: "Double-cliquez pour lancer %@", .german: "Doppelklicken, um %@ zu starten", .arabic: "انقر نقرًا مزدوجًا لتشغيل %@"
        ],
        .pageAccessibility: [
            .simplifiedChinese: "第 %d 页，共 %d 页", .traditionalChinese: "第 %d 頁，共 %d 頁", .japanese: "%d / %d ページ", .chinese: "第 %d 页，共 %d 页",
            .english: "Page %d of %d", .french: "Page %d sur %d", .german: "Seite %d von %d", .arabic: "الصفحة %d من %d"
        ],
        .moveToTrashTitle: [
            .simplifiedChinese: "移到废纸篓？", .traditionalChinese: "移到垃圾桶？", .japanese: "ゴミ箱に入れますか？", .chinese: "移到废纸篓？",
            .english: "Move to Trash?", .french: "Placer dans la corbeille ?", .german: "In den Papierkorb bewegen?", .arabic: "نقل إلى سلة المهملات؟"
        ],
        .moveToTrash: [
            .simplifiedChinese: "移到废纸篓", .traditionalChinese: "移到垃圾桶", .japanese: "ゴミ箱に入れる", .chinese: "移到废纸篓",
            .english: "Move to Trash", .french: "Placer dans la corbeille", .german: "In den Papierkorb bewegen", .arabic: "نقل إلى سلة المهملات"
        ],
        .cancel: [
            .simplifiedChinese: "取消", .traditionalChinese: "取消", .japanese: "キャンセル", .chinese: "取消",
            .english: "Cancel", .french: "Annuler", .german: "Abbrechen", .arabic: "إلغاء"
        ],
        .moveToTrashMessage: [
            .simplifiedChinese: "这会从磁盘移除 %@。系统应用不能删除。", .traditionalChinese: "這會從磁碟移除 %@。系統 App 不能刪除。", .japanese: "%@ をディスクから削除します。システムアプリは削除できません。", .chinese: "这会从磁盘移除 %@。系统应用不能删除。",
            .english: "This removes %@ from disk. System apps cannot be deleted.", .french: "Cela retire %@ du disque. Les apps système ne peuvent pas être supprimées.", .german: "Dadurch wird %@ vom Laufwerk entfernt. System-Apps können nicht gelöscht werden.", .arabic: "سيؤدي هذا إلى إزالة %@ من القرص. لا يمكن حذف تطبيقات النظام."
        ],
        .unableToMoveToTrash: [
            .simplifiedChinese: "无法移到废纸篓", .traditionalChinese: "無法移到垃圾桶", .japanese: "ゴミ箱に入れられません", .chinese: "无法移到废纸篓",
            .english: "Unable to Move to Trash", .french: "Impossible de placer dans la corbeille", .german: "Konnte nicht in den Papierkorb bewegt werden", .arabic: "تعذر النقل إلى سلة المهملات"
        ],
        .ok: [
            .simplifiedChinese: "好", .traditionalChinese: "好", .japanese: "OK", .chinese: "好",
            .english: "OK", .french: "OK", .german: "OK", .arabic: "حسنًا"
        ]
    ]
}
