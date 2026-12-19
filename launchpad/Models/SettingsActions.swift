//
//  SettingsActions.swift
//  OrbitPad
//
//  Commands exposed by the app coordinator to the settings UI.
//

import Foundation

struct SettingsActions {
    typealias Action = @MainActor () async throws -> Bool

    let openLauncher: @MainActor () -> Void
    let refreshApplications: Action
    let resetLayout: Action
}
