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

struct SettingsDescription: View {
    let text: String
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.primary.opacity(contrast == .increased ? 0.9 : 0.64))
            .lineSpacing(2)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct SettingsBadge: ViewModifier {
    let tint: Color
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        content
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(tint.opacity(scheme == .dark ? 0.13 : 0.09), in: shape)
            .contentShape(shape)
    }
}

struct SettingsStatus: View {
    enum Kind { case complete, listening, receiving }
    let text: String
    let kind: Kind
    let identifier: String
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let tint = kind == .listening ? Color.secondary :
            (scheme == .dark ? Color.mint : Color(red: 0.03, green: 0.46, blue: 0.29))
        HStack(spacing: 5) {
            Image(systemName: kind == .complete ? "checkmark.circle.fill" : "circle.fill")
                .font(.system(size: kind == .complete ? 11 : 6))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(text)
                .foregroundStyle(contrast == .increased ? .primary : tint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .modifier(SettingsBadge(tint: tint))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

struct SettingsNotice<Action: View>: View {
    let message: String
    let action: Action
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    init(_ message: String, @ViewBuilder action: () -> Action = { EmptyView() }) {
        self.message = message
        self.action = action()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        let dark = scheme == .dark
        let amber = dark ? Color(red: 1, green: 0.72, blue: 0.29) : Color(red: 0.90, green: 0.53, blue: 0.06)
        let ink = dark ? Color(red: 1, green: 0.86, blue: 0.67) : Color(red: 0.43, green: 0.26, blue: 0.07)
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 16, weight: .semibold))
                .symbolRenderingMode(.palette)
                .foregroundStyle(dark ? Color.black.opacity(0.8) : .white, amber.gradient)
                .frame(width: 18, height: 16)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(contrast == .increased ? Color.primary : ink)
                    .lineSpacing(3)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                action
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(11)
        .background {
            shape.fill(LinearGradient(colors: [amber.opacity(dark ? 0.14 : 0.11),
                                               amber.opacity(dark ? 0.085 : 0.055)],
                                      startPoint: .leading, endPoint: .trailing))
        }
        .overlay {
            if contrast == .increased {
                shape.strokeBorder(ink.opacity(0.65)).allowsHitTesting(false)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
    }
}

struct SettingsSystemLink: View {
    let title: String
    var showsBackground = false
    let action: () -> Void

    private var label: some View {
        HStack(spacing: 4) {
            Text(title).fixedSize(horizontal: false, vertical: true)
            Image(systemName: "arrow.up.forward")
                .font(.system(size: 10, weight: .semibold))
                .accessibilityHidden(true)
        }
    }

    var body: some View {
        if showsBackground {
            Button(action: action) {
                label.modifier(SettingsBadge(tint: .blue))
                    .foregroundStyle(Color(nsColor: .linkColor))
            }
            .buttonStyle(.plain)
        } else {
            Button(action: action) { label }
                .buttonStyle(.link)
                .font(.system(size: 12, weight: .medium))
        }
    }
}

struct SettingsRow<Accessory: View, Control: View>: View {
    let text: String
    let symbol: String
    let tint: Color
    let detail: String?
    let accessory: Accessory
    let control: Control

    init(text: String, symbol: String, tint: Color, detail: String? = nil,
         @ViewBuilder accessory: () -> Accessory = { EmptyView() },
         @ViewBuilder control: () -> Control) {
        self.text = text
        self.symbol = symbol
        self.tint = tint
        self.detail = detail
        self.accessory = accessory()
        self.control = control()
    }

    private var title: some View {
        Text(text)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityHidden(true)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 11) {
                SettingsSymbol(name: symbol, tint: tint)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 9) { title; accessory }
                    VStack(alignment: .leading, spacing: 5) { title; accessory }
                }
                Spacer(minLength: 1)
                control.accessibilityLabel(text)
            }
            if let detail {
                SettingsDescription(text: detail)
                    .padding(.leading, 36)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, detail == nil ? 9 : 13)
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
