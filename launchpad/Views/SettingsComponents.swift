import SwiftUI

struct SettingsSymbol: View {
    let name: String
    let tint: Color

    var body: some View {
        Image(systemName: name)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 25, height: 25)
            .background(tint.gradient, in: .rect(cornerRadius: 7))
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.black.opacity(0.06)) }
            .accessibilityHidden(true)
    }
}

struct SettingsGroup<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 17)
        VStack(alignment: .leading, spacing: 0, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                shape.fill(scheme == .dark ? Color.white.opacity(0.065) : Color.white)
                    .shadow(color: .black.opacity(0.038), radius: 3, y: 1)
            }
            .overlay {
                shape.strokeBorder(.primary.opacity(contrast == .increased ? 0.38 : 0.085))
                    .allowsHitTesting(false)
            }
    }
}

struct SettingsRow<Control: View>: View {
    let text: String
    let symbol: String
    let tint: Color
    @ViewBuilder let control: () -> Control

    var body: some View {
        HStack(spacing: 11) {
            SettingsSymbol(name: symbol, tint: tint)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            Spacer(minLength: 1)
            control().accessibilityLabel(text)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .frame(minHeight: 55)
    }
}

struct SettingsDivider: View {
    var body: some View {
        Divider().padding(.leading, 52).padding(.trailing, 16).opacity(0.62)
    }
}

struct SettingsActionRow: View {
    let text: String
    let symbol: String
    var tint: Color = .accentColor
    var accessory: String? = "chevron.forward"
    var destructive = false
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(role: destructive ? .destructive : nil, action: action) {
            HStack(spacing: 11) {
                SettingsSymbol(name: symbol, tint: tint)
                Text(text)
                    .foregroundStyle(destructive ? Color.red : .primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if let accessory {
                    Image(systemName: accessory)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .frame(minHeight: 51)
            .background {
                if hovered { RoundedRectangle(cornerRadius: 12).fill(.primary.opacity(0.045)).padding(5) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

struct SettingsKeycap: View {
    let label: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Text(verbatim: label)
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .frame(minWidth: 27, minHeight: 24)
            .background {
                let shape = RoundedRectangle(cornerRadius: 6)
                shape.fill(scheme == .dark ? Color.white.opacity(0.1) : Color(white: 0.97))
                    .shadow(color: .black.opacity(0.14), radius: 0.5, y: 1)
                    .overlay { shape.strokeBorder(.primary.opacity(0.13)) }
            }
    }
}

/// Appearance and scrolling share the same full-tile hit target and selection cue.
struct SettingsPreviewChoice<Preview: View>: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @ViewBuilder let preview: (Bool) -> Preview
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 9) {
                preview(hovered)
                    .accessibilityHidden(true)
                    .padding(3)
                    .overlay {
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(Color.accentColor.opacity(selected ? 1 : (hovered ? 0.4 : 0)),
                                          lineWidth: selected ? 2.5 : 1.5)
                    }
                HStack(spacing: 5) {
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)
                    }
                    Text(title)
                        .font(.system(size: 13, weight: selected ? .semibold : .regular))
                        .lineLimit(2)
                        .minimumScaleFactor(0.86)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
