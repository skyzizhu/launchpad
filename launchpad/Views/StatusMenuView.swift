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
            menuRow(
                title: settings.text(.openOrbitPad),
                icon: .application,
                action: onOpen
            )

            separator

            menuRow(
                title: settings.text(.settings),
                icon: .system("gearshape"),
                action: onSettings
            )

            separator

            menuRow(
                title: settings.text(.quit),
                icon: .system("power"),
                shortcut: "⌘ Q",
                action: onQuit
            )
        }
        .padding(.vertical, 6)
        .background(StatusMenuMaterial().clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous)))
        .overlay {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Color.white.opacity(0.24), lineWidth: 0.6)
        }
        .environment(\.layoutDirection, settings.layoutDirection)
        .environment(\.locale, settings.locale)
        .preferredColorScheme(settings.colorScheme)
    }

    private func menuRow(
        title: String,
        icon: MenuIcon,
        shortcut: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                menuIcon(icon)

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

    @ViewBuilder
    private func menuIcon(_ icon: MenuIcon) -> some View {
        switch icon {
        case .application:
            Image(nsImage: NSApp.applicationIconImage ?? NSImage())
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
        case .system(let name):
            Image(systemName: name)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(.primary)
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
        }
    }

    private var separator: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.12))
            .frame(height: 1)
            .padding(.horizontal, 12)
            .padding(.vertical, 3)
    }
}

private enum MenuIcon {
    case application
    case system(String)
}

private struct StatusMenuMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = .popover
        nsView.blendingMode = .behindWindow
        nsView.state = .active
    }
}
