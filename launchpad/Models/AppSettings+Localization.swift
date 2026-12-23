import SwiftUI

extension AppSettings {
    nonisolated enum Language: String, CaseIterable, Identifiable {
        case system
        case simplifiedChinese
        case traditionalChinese
        case japanese
        case korean
        case english
        case french
        case german
        case spanish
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
            case .spanish: return "es"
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
            case .spanish: return "Español"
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
            preferred(in: Locale.preferredLanguages)
        }

        static func preferred(in identifiers: [String]) -> Language {
            for identifier in identifiers {
                let language = Locale.Language(identifier: identifier)
                switch language.languageCode?.identifier {
                case "zh": return language.script?.identifier == "Hant" ? .traditionalChinese : .simplifiedChinese
                case "ja": return .japanese
                case "ko": return .korean
                case "en": return .english
                case "fr": return .french
                case "de": return .german
                case "es": return .spanish
                case "ar": return .arabic
                default: continue
                }
            }
            return .english
        }
    }

    nonisolated enum TextKey: String, CaseIterable {
        case settings
        case systemIntegration
        case gridDescription
        case scrollDirection
        case horizontalPages
        case verticalScroll
        case continuousDescription
        case scrollToEnds
        case localStorage
        case general
        case appearance
        case materialStyle
        case liquidGlass
        case frostedGlass
        case noBackdrop
        case pictureBackdrop
        case colorBackdrop
        case pictureSource
        case builtInWallpaper
        case desktopWallpaper
        case customWallpaper
        case chooseWallpaper
        case backdropColor
        case wallpaperUnavailable
        case allowWallpaper
        case wallpaperPermission
        case wallpaperGrantPrompt
        case wallpaperGrantFailed
        case wallpaperImportFailed
        case defaultBackdropColor, mintGreen, lilac, blushPink, apricot, pearlGray
        case shortcuts
        case layout
        case about
        case theme
        case themeSystem
        case themeLight
        case themeDark
        case language
        case languageSystem
        case launchAtLogin
        case showMenuBarIcon
        case backgroundMode
        case backgroundModeHint
        case addToDock, addedToDock, replaceDockCopy, otherDockCopy, dockInstallHint, dockManualHint
        case showFrequentApps
        case launchAtLoginRequiresApproval
        case launchAtLoginUnavailable
        case openLoginItemsSettings
        case spaceKey, unknownKey
        case toggleLauncher, restoreShortcut, previousPage, nextPage, jumpToTop, jumpToBottom
        case recordShortcut
        case recordingShortcut
        case shortcutConflictWarning
        case shortcutRequirement
        case shortcutRegistrationUnavailable
        case pageNavigationShortcut
        case trackpadGesture
        case hotCorner, hotCornerHint, topLeft, topRight, bottomLeft, bottomRight
        case showDockBadges, dockBadgeHint, badgePermission, badgeUnavailable
        case trackpadThumbTwoFingers
        case trackpadOff
        case trackpadThumbThreeFingers
        case trackpadThumbFourFingers
        case trackpadPinchBehavior
        case trackpadReady
        case trackpadReceiving
        case trackpadUnavailable
        case trackpadPrivateAPIHint
        case systemAppsGestureConflictMessage
        case openTrackpadSettings
        case iconSize
        case iconSmall
        case iconMedium
        case iconLarge
        case loginPromptTitle
        case loginPromptMessage
        case loginEnable
        case loginNotNow
        case launchFailed
        case trashFailed
        case trashForbiddenSystem
        case layoutTooNew
        case refreshApplications
        case resetLayout
        case resetLayoutTitle
        case resetLayoutMessage
        case operationComplete
        case applicationVersion
        case dataAndPrivacy
        case privacyPolicy
        case openOrbitPad, dismissLauncher
        case quit
        case latestApps, newlyInstalled, frequentApps, newBadge
        case pinApp, unpinApp, pinnedApps, excludeFrequent, allowFrequent
        case search
        case clearSearch
        case searchHint
        case noSearchResults, searchSuggestion
        case open
        case showInFinder
        case removeFromOrbitPad
        case rearrange
        case folderPlaceholder
        case renameFolder, closeFolder
        case folderAccessibility
        case folderHint
        case appHint
        case pageAccessibility
        case gridItemAccessibility
        case moveToTrashTitle
        case moveToTrash
        case cancel
        case moveToTrashMessage
        case trashInUse
        case trashReadOnly
        case trashServiceUnavailable
        case appManagement
        case trashAutomationDenied
        case openAutomation
        case trashFinderFallback
        case unableToMoveToTrash
        case ok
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

    var privacyPolicyURL: URL? {
        let file: String
        switch effectiveLanguage {
        case .simplifiedChinese, .traditionalChinese:
            file = "PRIVACY.zh-CN.md"
        default:
            file = "PRIVACY.md"
        }
        return URL(string: "https://github.com/skyzizhu/launchpad/blob/main/\(file)")
    }

    func title(for theme: Theme) -> String {
        switch theme {
        case .system: return text(.themeSystem)
        case .light: return text(.themeLight)
        case .dark: return text(.themeDark)
        }
    }

    func title(for size: LauncherIconSize) -> String {
        switch size {
        case .small: return text(.iconSmall)
        case .medium: return text(.iconMedium)
        case .large: return text(.iconLarge)
        }
    }

    func title(for language: Language) -> String {
        language == .system ? text(.languageSystem) : language.title
    }

    func title(for gesture: TrackpadGesturePreset) -> String {
        switch gesture {
        case .disabled: return text(.trackpadOff)
        case .threeFingerPinch: return text(.trackpadThumbTwoFingers)
        case .fourFingerPinch: return text(.trackpadThumbThreeFingers)
        case .fiveFingerPinch: return text(.trackpadThumbFourFingers)
        }
    }

    func text(_ key: TextKey) -> String {
        Self.text(key, in: effectiveLanguage)
    }

    nonisolated static func text(_ key: TextKey, in language: Language) -> String {
        localized[key]?[language.resolved] ?? localized[key]?[.english] ?? key.rawValue
    }

    nonisolated static func currentFormat(_ key: TextKey, _ values: CVarArg...) -> String {
        String(format: currentText(key), arguments: values)
    }

    nonisolated static func currentText(_ key: TextKey) -> String {
        text(key, in: storedLanguage)
    }

    func format(_ key: TextKey, _ values: CVarArg...) -> String {
        String(format: text(key), locale: locale, arguments: values)
    }
}
