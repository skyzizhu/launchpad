//
//  WiggleModifier.swift
//  OrbitPad
//
//  Classic Launchpad-style "jiggle" for edit mode. Each icon wiggles with a
//  slightly different phase so the grid feels alive. Reduce Motion disables it.
//

import SwiftUI

struct WiggleModifier: ViewModifier {
    let active: Bool
    /// Per-icon phase offset so neighbors don't move in lockstep.
    let phase: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let enabled = active && !reduceMotion

        TimelineView(.animation(minimumInterval: 1.0 / 45.0, paused: !enabled)) { timeline in
            let value = enabled ? transformValue(at: timeline.date) : .zero

            content
                .rotationEffect(.degrees(value.angle))
                .offset(x: value.xOffset)
                .animation(enabled ? nil : .easeOut(duration: 0.12), value: active)
        }
    }

    private func transformValue(at date: Date) -> WiggleTransform {
        let speed = 19.0 + phase.truncatingRemainder(dividingBy: 2.4)
        let time = date.timeIntervalSinceReferenceDate
        let wave = sin((time * speed) + phase * 7.0)
        let secondary = sin((time * speed * 0.55) + phase * 11.0)

        return WiggleTransform(
            angle: wave * 1.05,
            xOffset: secondary * 0.28
        )
    }

    private struct WiggleTransform: Equatable {
        var angle: Double
        var xOffset: Double

        static let zero = WiggleTransform(angle: 0, xOffset: 0)
    }
}

extension View {
    func wiggle(active: Bool, phase: Double = 0) -> some View {
        modifier(WiggleModifier(active: active, phase: phase))
    }
}
