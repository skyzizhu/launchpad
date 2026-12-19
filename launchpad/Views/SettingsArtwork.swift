import SwiftUI

/// A small illustration of the launcher, drawn at the current display scale.
/// No desktop capture or access to the user's wallpaper is needed.
struct SettingsWallpaper: View {
    let dark: Bool

    var body: some View {
        ZStack {
            LinearGradient(colors: dark
                           ? [Color(red: 0.08, green: 0.09, blue: 0.27), .indigo, .purple]
                           : [Color(red: 0.28, green: 0.67, blue: 1), .cyan.opacity(0.48), .white],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Ridge(level: 0.52, slope: 0.42)
                .fill(LinearGradient(colors: dark ? [.indigo, .purple, .pink.opacity(0.7)] :
                                        [.blue.opacity(0.75), .indigo.opacity(0.52), .pink.opacity(0.44)],
                                     startPoint: .leading, endPoint: .trailing))
            Ridge(level: 0.40, slope: -0.45)
                .fill(LinearGradient(colors: dark ? [.blue.opacity(0.85), .indigo, .black.opacity(0.74)] :
                                        [.cyan, .blue.opacity(0.9), .indigo.opacity(0.85)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            Ridge(level: 0.87, slope: 0.43)
                .fill(LinearGradient(colors: dark ? [.indigo, Color(red: 0.04, green: 0.07, blue: 0.23)] :
                                        [.indigo.opacity(0.7), .blue, .cyan.opacity(0.78)],
                                     startPoint: .leading, endPoint: .trailing))
        }
        .accessibilityHidden(true)
    }

    private struct Ridge: Shape {
        let level: CGFloat
        let slope: CGFloat

        func path(in rect: CGRect) -> Path {
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: rect.width * x, y: rect.height * y)
            }
            return Path { path in
                path.move(to: p(0, level))
                path.addCurve(to: p(1, level - slope),
                              control1: p(0.38, level + slope * 0.52),
                              control2: p(0.64, level - slope * 0.96))
                path.addLine(to: p(1, 1))
                path.addLine(to: p(0, 1))
                path.closeSubpath()
            }
        }
    }
}

struct ThemeThumbnail: View {
    let theme: AppSettings.Theme
    let size: LauncherIconSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            preview(dark: theme == .dark)
            if theme == .system {
                preview(dark: true)
                    .mask {
                        HStack(spacing: 0) {
                            Color.clear
                            Color.black
                        }
                    }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .clipShape(.rect(cornerRadius: 11))
        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(.black.opacity(0.09)) }
        .accessibilityHidden(true)
    }

    private func preview(dark: Bool) -> some View {
        SettingsWallpaper(dark: dark)
            .overlay {
                GeometryReader { proxy in
                    let edge = min(proxy.size.width / 9.8, proxy.size.height / 5.7)
                    let shape = RoundedRectangle(cornerRadius: edge * 0.58)
                    VStack(spacing: edge * 0.32) {
                        Capsule().fill(.primary.opacity(0.17)).frame(width: edge * 1.9, height: 4)
                        MiniatureGrid(columns: 6, rows: 2, pitch: edge * 1.19, scale: size.scale)
                        HStack(spacing: 3) {
                            ForEach(0..<3) { i in
                                Circle().fill(.primary.opacity(i == 0 ? 0.75 : 0.28)).frame(width: 3, height: 3)
                            }
                        }
                    }
                    .frame(width: proxy.size.width * 0.80, height: proxy.size.height * 0.79)
                    .background {
                        shape.fill(dark ? Color.black.opacity(0.46) : Color.white.opacity(0.66))
                            .shadow(color: .black.opacity(0.16), radius: 5, y: 2)
                            .overlay { shape.strokeBorder(.white.opacity(dark ? 0.3 : 0.75), lineWidth: 0.75) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .environment(\.colorScheme, dark ? .dark : .light)
                    .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: size)
                }
            }
    }
}

/// Shared icon artwork for the theme and scrolling previews.
struct MiniatureGrid: View {
    let columns: Int
    let rows: Int
    let pitch: CGFloat
    let scale: CGFloat
    var firstIcon = 0

    private static let colors: [Color] = [.blue, .green, .orange, .pink, .indigo, .teal,
                                          .purple, .cyan, .red, .yellow, .mint, .blue]
    private static let symbols = ["safari.fill", "message.fill", "sun.max.fill", "music.note", "moon.fill", "camera.fill",
                                  "play.fill", "envelope.fill", "heart.fill", "lightbulb.fill", "leaf.fill", "cloud.fill"]

    var body: some View {
        let edge = pitch * 0.66 * scale
        VStack(spacing: 0) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<columns, id: \.self) { column in
                        let index = (firstIcon + row * columns + column) % Self.colors.count
                        RoundedRectangle(cornerRadius: edge * 0.26)
                            .fill(Self.colors[index].gradient)
                            .frame(width: edge, height: edge)
                            .overlay {
                                if pitch >= 12 {
                                    Image(systemName: Self.symbols[index])
                                        .font(.system(size: edge * 0.55, weight: .medium))
                                        .foregroundStyle(.white)
                                }
                            }
                            .frame(width: pitch, height: pitch)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Hover moves just the icons. The search bar stays anchored like the launcher.
struct ScrollDirectionThumbnail: View {
    let direction: LauncherScrollDirection
    let size: LauncherIconSize
    let hovered: Bool
    var previewPosition: Int? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var vertical: Bool { direction == .vertical }
    private var advanced: Bool { hovered && !reduceMotion }
    private var page: Int { previewPosition ?? (advanced ? 1 : 0) }
    private var scrollFraction: CGFloat { previewPosition.map { CGFloat($0) / 2 } ?? (advanced ? 1 : 0) }

    var body: some View {
        SettingsWallpaper(dark: scheme == .dark)
            .overlay {
                GeometryReader { proxy in
                    let pitch = min(proxy.size.width / 9.8, proxy.size.height / 5.9)
                    let width = pitch * 7.65
                    let height = pitch * 4.55
                    let shell = RoundedRectangle(cornerRadius: pitch * 0.55)
                    VStack(spacing: 0) {
                        Capsule().fill(.primary.opacity(0.18))
                            .frame(width: pitch * 2.4, height: 4)
                            .frame(height: pitch * 0.8)
                        if vertical {
                            scrollingGrid(pitch: pitch)
                        } else {
                            pagedGrid(pitch: pitch)
                        }
                    }
                    .frame(width: width, height: height, alignment: .top)
                    .background {
                        shell.fill(scheme == .dark ? Color.black.opacity(0.5) : .white.opacity(0.76))
                            .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                    }
                    .clipShape(shell)
                    .overlay { shell.strokeBorder(.white.opacity(0.5), lineWidth: 0.8) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay {
                        if vertical {
                            VStack {
                                chevron("chevron.up")
                                Spacer()
                                chevron("chevron.down")
                            }
                            .padding(.vertical, 3)
                        } else {
                            HStack {
                                chevron("chevron.left")
                                Spacer()
                                chevron("chevron.right")
                            }
                            .padding(.horizontal, 7)
                        }
                    }
                    .animation(reduceMotion ? nil : .smooth(duration: advanced ? 0.85 : 0.45), value: advanced)
                    .animation(reduceMotion ? nil : .smooth(duration: 0.36), value: previewPosition)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .clipShape(.rect(cornerRadius: 11))
            .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(.black.opacity(0.09)) }
    }

    private func chevron(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 11, weight: .heavy))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.5), radius: 1.5, y: 1)
    }

    private func pagedGrid(pitch: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: pitch) {
                MiniatureGrid(columns: 7, rows: 3, pitch: pitch, scale: size.scale)
                MiniatureGrid(columns: 7, rows: 3, pitch: pitch, scale: size.scale, firstIcon: 5)
                if previewPosition != nil {
                    MiniatureGrid(columns: 7, rows: 3, pitch: pitch, scale: size.scale, firstIcon: 9)
                }
            }
            .fixedSize()
            .offset(x: -CGFloat(page) * 8 * pitch)
            .frame(width: pitch * 7, alignment: .leading)
            .clipped()
            HStack(spacing: 4) {
                ForEach(0..<3) { index in
                    let active = index == page
                    Capsule().fill(.primary.opacity(active ? 0.75 : 0.26))
                        .frame(width: active ? 9 : 4, height: 4)
                }
            }
            .frame(height: pitch * 0.75)
        }
    }

    private func scrollingGrid(pitch: CGFloat) -> some View {
        MiniatureGrid(columns: 7, rows: 6, pitch: pitch, scale: size.scale)
            .offset(y: -pitch * 2.25 * scrollFraction)
            .frame(height: pitch * 3.75, alignment: .top)
            .clipped()
            .overlay(alignment: .topTrailing) {
                Capsule().fill(.primary.opacity(0.38))
                    .frame(width: 3, height: pitch * 1.5)
                    .offset(x: pitch * 0.15, y: pitch * 1.9 * scrollFraction)
            }
    }
}
