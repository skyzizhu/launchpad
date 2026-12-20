import SwiftUI

/// One live glass effect per surface. A neutral scrim keeps the desktop's
/// colours visible and gives the white captions contrast on light backgrounds.
struct LauncherGlass<S: Shape>: View {
    enum Surface { case panel, folder, control }

    let shape: S
    let surface: Surface
    @Environment(\.launcherMaterial) private var material
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme
    @Environment(\.lightLauncherHeader) private var lightHeader

    private var dimming: Double {
        switch surface {
        case .panel: scheme == .dark ? 0.44 : 0.29
        case .folder: scheme == .dark ? 0.24 : 0.16
        case .control: 0.30
        }
    }

    var body: some View {
        ZStack {
            if reduceTransparency {
                shape.fill(Color(nsColor: .windowBackgroundColor))
            } else if material == .frosted {
                shape.fill(.regularMaterial)
                if lightHeader && surface == .control && contrast == .standard {
                    shape.fill(.white.opacity(0.08))
                }
            } else if contrast == .increased {
                Color.clear.glassEffect(.regular, in: shape)
            } else {
                let inset = ShadowStyle.inner(color: .black.opacity(0.4), radius: surface == .control ? 2 : 5, y: 2)
                shape.fill(.black.opacity(dimming).shadow(inset))
                Color.clear.glassEffect(.clear, in: shape)
            }

            if lightHeader && surface == .control {
                shape.stroke(.white.opacity(contrast == .increased ? 0.85 : 0.45),
                             lineWidth: contrast == .increased ? 1.5 : 1)
            } else if reduceTransparency || contrast == .increased || material == .frosted {
                shape.stroke(.primary.opacity(contrast == .increased ? 0.60 : 0.16),
                             lineWidth: contrast == .increased ? 1.5 : 1)
            } else {
                // Opposing highlights follow the actual shell as a folder
                // expands, leaving the center transparent and free of blur layers.
                shape.stroke(
                    LinearGradient(colors: [.white.opacity(0.64), .white.opacity(0.10),
                                            .white.opacity(0.05), .white.opacity(0.46)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: surface == .panel ? 2 : 1
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Controls sit on their own material, independent of a photo's caption tone.
/// Clear glass needs light symbols and a matching AppKit field editor.
struct LauncherControlAppearance: ViewModifier {
    @Environment(\.lightLauncherHeader) private var lightHeader
    @Environment(\.launcherMaterial) private var material
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let clearGlass = material == .liquid && !reduceTransparency && contrast != .increased
        content
            .environment(\.colorScheme, clearGlass || lightHeader ? .dark : scheme)
            .environment(\.wallpaperBrightness, nil)
    }
}

/// The desktop is already blurred by the panel. Let its colour show through
/// the header instead of stacking a second dark system material on top.
struct HeaderControlBackground<S: InsettableShape>: View {
    let shape: S
    @Environment(\.desktopFrostHeader) private var desktopFrost
    @Environment(\.lightLauncherHeader) private var light
    @Environment(\.displayScale) private var scale

    var body: some View {
        if desktopFrost {
            let tint = Color(red: 0.06, green: 0.10, blue: 0.16)
            let fill = [tint.opacity(light ? 0.35 : 0.21), tint.opacity(light ? 0.43 : 0.29)]
            let rim = [Color.white.opacity(light ? 0.62 : 0.27), .white.opacity(light ? 0.26 : 0.09)]
            shape.fill(LinearGradient(colors: fill, startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(light ? 0.07 : 0.12), radius: 2, y: 1)
                .overlay {
                    shape.strokeBorder(LinearGradient(colors: rim, startPoint: .top, endPoint: .bottom),
                                       lineWidth: 1 / scale)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            LauncherGlass(shape: shape, surface: .control)
        }
    }
}

struct HeaderLabelContrast: ViewModifier {
    @Environment(\.desktopFrostHeader) private var desktopFrost

    func body(content: Content) -> some View {
        content.shadow(color: desktopFrost ? .black.opacity(0.32) : .clear, radius: 1, y: 0.5)
    }
}

struct LauncherFieldBackground: View {
    let focused: Bool
    @Environment(\.lightLauncherHeader) private var lightHeader
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HeaderControlBackground(shape: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder((lightHeader ? Color.white : .accentColor)
                        .opacity(contrast == .increased ? 1 : 0.88), lineWidth: 2)
                    .opacity(focused ? 1 : 0)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: focused)
            }
            .allowsHitTesting(false)
    }
}

/// Home and folder captions share the photo's brightness. System materials
/// keep their native foreground.
struct LauncherGlassCaption: ViewModifier {
    @Environment(\.launcherMaterial) private var material
    @Environment(\.wallpaperBrightness) private var wallpaperBrightness
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        if material == .frosted, let wallpaperBrightness {
            let tone = FrostedWallpaper.Tone(brightness: wallpaperBrightness, scheme: scheme, contrast: contrast)
            content
                .foregroundStyle(tone.whiteLabels ? Color.white : .black)
                .shadow(color: tone.whiteLabels ? .black.opacity(0.85) : .white.opacity(0.80), radius: 1.5, y: 1)
        } else {
            let clearGlass = material == .liquid && !reduceTransparency && contrast != .increased
            content
                .foregroundStyle(clearGlass ? Color.white : Color.primary)
                .shadow(color: clearGlass ? .black.opacity(0.82) : .clear, radius: 1.5, y: 1)
        }
    }
}
