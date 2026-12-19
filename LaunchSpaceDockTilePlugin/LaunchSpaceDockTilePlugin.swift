//
//  LaunchSpaceDockTilePlugin.swift
//  LaunchSpaceDockTilePlugin
//
//  Adds LaunchSpace-specific commands to the menu of its persistent Dock tile.
//  This bundle is loaded by the Dock, not by the LaunchSpace process.
//

import AppKit

final class LaunchSpaceDockTilePlugin: NSObject, NSDockTilePlugIn {
    private var retainedMenu: NSMenu?

    func setDockTile(_ dockTile: NSDockTile?) {
        // LaunchSpace uses the application icon supplied by the Dock. No custom
        // tile drawing is needed; the plug-in exists only to provide its menu.
    }

    func dockMenu() -> NSMenu? {
        let menu = NSMenu()
        let settingsItem = NSMenuItem(
            title: Self.localizedSettingsTitle,
            action: #selector(openSettings),
            keyEquivalent: ""
        )
        settingsItem.target = self
        menu.addItem(settingsItem)
        retainedMenu = menu
        return menu
    }

    @objc private func openSettings() {
        guard let url = URL(string: "launchspace://settings") else { return }
        NSWorkspace.shared.open(url)
    }

    private static var localizedSettingsTitle: String {
        for identifier in Locale.preferredLanguages {
            let language = Locale.Language(identifier: identifier)
            switch language.languageCode?.identifier {
            case "zh": return language.script?.identifier == "Hant" ? "設定" : "设置"
            case "ja": return "設定"
            case "ko": return "설정"
            case "en": return "Settings"
            case "fr": return "Réglages"
            case "de": return "Einstellungen"
            case "es": return "Ajustes"
            case "ar": return "الإعدادات"
            default: continue
            }
        }
        return "Settings"
    }
}
