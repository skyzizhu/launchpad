import SwiftUI

/// A stationary sibling of the animated icon grid. Only the unadorned
/// frosted mode asks the window server to blur other windows.
struct LauncherBackdrop: View {
    let appearance: LauncherAppearance
    let radius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if appearance.material == .liquid {
            // The stationary backdrop has its own hosting view. It doesn't
            // inherit the material set on the animated grid's SwiftUI tree.
            LauncherGlass(shape: shape, surface: .panel)
                .environment(\.launcherMaterial, appearance.material)
        } else {
            ZStack {
                if appearance.usesFrostedArtwork {
                    FrostedArtwork(appearance: appearance)
                } else if opaque {
                    shape.fill(Color(nsColor: .windowBackgroundColor))
                } else {
                    DesktopFrost(radius: radius)
                }
                shape.strokeBorder(.primary.opacity(contrast == .increased ? 0.43 : 0.13), lineWidth: 1)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: scheme) { _, scheme in
                if appearance.source == .builtIn, appearance.background == .image {
                    appearance.refresh(on: nil, scheme: scheme)
                }
            }
        }
    }
}

/// Keep the original wallpaper visible inside the moving outline.
struct FolderBackdrop: View {
    let appearance: LauncherAppearance
    let shell: FolderShell
    let expanded: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let dark = scheme == .dark
        // End on the same shadow as the icon in the launcher grid.
        let shadow = Color.black.opacity(expanded ? (dark ? 0.34 : 0.19) : 0.32)
        let radius: CGFloat = expanded ? 16 : 3
        let offset: CGFloat = expanded ? 6 : 2
        if appearance.usesFrostedArtwork {
            ZStack {
                shell.fill(shadow).blur(radius: radius).offset(y: offset)
                    .clipShape(FolderHomeMask(shell: shell))
                // Match the compact folder tile as the preview icons return.
                shell.fill(Color(nsColor: .controlBackgroundColor).opacity(expanded ? 0 : 0.55))
                shell.stroke(contrast == .increased ? Color.primary.opacity(0.65) : .white.opacity(expanded ? 0.30 : 0.15),
                             lineWidth: contrast == .increased ? 1.5 : 1)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        } else if appearance.material == .frosted {
            // The live system material should be gone before the home tile
            // takes over, including when a wallpaper is temporarily unavailable.
            ZStack {
                shell.fill(Color(nsColor: .controlBackgroundColor).opacity(expanded ? 0 : 0.55))
                shell.stroke(.white.opacity(expanded ? 0 : 0.15), lineWidth: 1)
                LauncherGlass(shape: shell, surface: .folder)
                    .opacity(expanded ? 1 : 0)
            }
            .shadow(color: shadow, radius: radius, y: offset)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        } else {
            LauncherGlass(shape: shell, surface: .folder)
                .shadow(color: shadow, radius: radius, y: offset)
        }
    }
}

/// Preserve the chosen hue and the preset tints. Only push extreme custom
/// colors further from the foreground when system labels would lose contrast.
struct FrostedColor: View {
    let rgb: Int
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    static func tintOpacity(rgb: Int, scheme: ColorScheme, contrast: ColorSchemeContrast) -> Double {
        if contrast == .increased { return 0.69 }
        let red = Double(rgb >> 16 & 255) / 255
        let green = Double(rgb >> 8 & 255) / 255
        let blue = Double(rgb & 255) / 255
        let brightness = 0.2126 * red + 0.7152 * green + 0.0722 * blue
        if scheme == .dark {
            return max(0.49, 1 - 0.42 / max(0.42, brightness))
        }
        return max(0.42, 1 - 0.46 / max(0.46, 1 - brightness))
    }

    var body: some View {
        LauncherAppearance.color(rgb)
            .overlay((scheme == .dark ? Color.black : .white)
                .opacity(Self.tintOpacity(rgb: rgb, scheme: scheme, contrast: contrast)))
    }
}

/// Keep aspect-fill and tint identical in the settings thumbnail and launcher.
struct FrostedArtwork: View {
    let appearance: LauncherAppearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if appearance.background == .color {
            FrostedColor(rgb: appearance.rgb)
        } else if let picture = appearance.picture {
            let tone = FrostedWallpaper.Tone(brightness: picture.brightness, scheme: scheme, contrast: contrast)
            Color(white: 0.18)
                .overlay {
                    Image(decorative: picture.image, scale: 1)
                        .resizable()
                        .scaledToFill()
                }
                .clipped()
                .overlay(.black.opacity(tone.dimming))
        }
    }
}

private struct DesktopFrost: NSViewRepresentable {
    let radius: CGFloat

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .popover
        view.state = .active
        // Window-server blur has its own mask, separate from the content clip.
        let inset = radius * 2
        let side = inset * 2 + 1
        let bounds = CGRect(x: 0, y: 0, width: side, height: side)
        let path = RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: bounds).cgPath
        let mask = NSImage(size: bounds.size, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setFillColor(gray: 1, alpha: 1)
            context.addPath(path)
            context.fillPath()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: inset, left: inset, bottom: inset, right: inset)
        mask.resizingMode = .stretch
        view.maskImage = mask
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
