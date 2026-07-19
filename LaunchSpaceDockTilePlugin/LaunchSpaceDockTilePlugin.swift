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
        let language = Locale.preferredLanguages.first?.lowercased() ?? "en"
        if language.hasPrefix("zh-hans") || language.hasPrefix("zh-cn") {
            return "设置"
        }
        if language.hasPrefix("zh-hant") || language.hasPrefix("zh-tw") || language.hasPrefix("zh-hk") {
            return "設定"
        }
        if language.hasPrefix("ja") { return "設定" }
        if language.hasPrefix("ko") { return "설정" }
        if language.hasPrefix("fr") { return "Réglages" }
        if language.hasPrefix("de") { return "Einstellungen" }
        if language.hasPrefix("ar") { return "الإعدادات" }
        return "Settings"
    }
}
