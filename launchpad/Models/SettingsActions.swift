//
//  SettingsActions.swift
//  OrbitPad
//
//  Commands exposed by the app coordinator to the settings UI.
//

import Foundation

struct SettingsActions {
    typealias Action = @MainActor () async throws -> Bool

    let refreshApplications: Action
    let resetLayout: Action
    let revealLayoutFile: Action
    let exportLayout: Action
    let importLayout: Action
}
