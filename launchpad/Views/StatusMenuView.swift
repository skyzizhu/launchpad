//
//  StatusMenuView.swift
//  OrbitPad
//
//  Custom status-bar context menu styled like a modern macOS menu bubble.
//

import AppKit
import SwiftUI

struct StatusMenuView: View {
    @ObservedObject var settings: AppSettings
    let onOpen: () -> Void
    let onSettings: () -> Void
    let onQuit: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            menuRow(title: settings.text(.openOrbitPad), action: onOpen)

            separator

            menuRow(title: settings.text(.settings), action: onSettings)

            separator

            menuRow(title: settings.text(.quit), shortcut: "⌘ Q", action: onQuit)
        }
        .padding(.vertical, 6)
        .background(StatusMenuMaterial().clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous)))
        .overlay {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Color.white.opacity(0.24), lineWidth: 0.6)
        }
        .environment(\.layoutDirection, settings.layoutDirection)
        .preferredColorScheme(.light)
    }

    private func menuRow(title: String, shortcut: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(title)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 16)

                if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(height: 28)
            .padding(.horizontal, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var separator: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.12))
            .frame(height: 1)
            .padding(.horizontal, 12)
            .padding(.vertical, 3)
    }
}

private struct StatusMenuMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .aqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = .popover
        nsView.blendingMode = .behindWindow
        nsView.state = .active
        nsView.appearance = NSAppearance(named: .aqua)
    }
}
