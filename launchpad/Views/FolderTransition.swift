import SwiftUI

/// Adjacent icons in a wide row may land on opposite ends of two
/// thumbnail rows. Give them room to pass, with no jump at either end.
struct FolderRowSeparation: ViewModifier, Animatable {
    var progress: CGFloat
    let rowOffset: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var displacement: CGFloat {
        let t = min(1, max(0, progress))
        return rowOffset * 5 * t * (1 - t) * (1 - t)
    }

    func body(content: Content) -> some View { content.offset(y: displacement) }
}

/// The contents follow the interpolated expansion of the shell. Reversing
/// direction retraces the current frame without starting any delayed tasks.
struct FolderFade: ViewModifier, Animatable {
    enum Layer { case preview, grid, titleBackdrop, title, close }
    var progress: CGFloat
    let layer: Layer
    let reduceMotion: Bool

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var opacity: Double {
        let t = min(1, max(0, progress))
        if reduceMotion {
            return layer == .preview ? 0 : t
        }

        func fade(_ start: CGFloat, _ end: CGFloat) -> CGFloat {
            let x = min(1, max(0, (t - start) / (end - start)))
            return x * x * (3 - 2 * x)
        }
        switch layer {
        case .preview: return 1 - fade(0.035, 0.29)
        case .grid: return fade(0.26, 0.74)
        case .titleBackdrop: return fade(0.24, 0.55)
        case .title: return fade(0.48, 0.94)
        case .close: return fade(0.78, 1)
        }
    }

    func body(content: Content) -> some View { content.opacity(opacity) }
}

struct FolderShell: Shape {
    let source: CGRect
    let destination: CGRect
    let radius: CGFloat
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var titleCenter: CGPoint {
        let x = source.midX + (destination.midX - source.midX) * progress
        let top = source.minY + (destination.minY - source.minY) * progress
        return CGPoint(x: x, y: max(20, top - 36))
    }

    func path(in rect: CGRect) -> Path {
        func interpolate(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * progress }
        let frame = CGRect(x: interpolate(source.minX, destination.minX),
                           y: interpolate(source.minY, destination.minY),
                           width: interpolate(source.width, destination.width),
                           height: interpolate(source.height, destination.height))
        return Path(roundedRect: frame, cornerRadius: interpolate(source.width * LaunchIconShape.cornerRatio, radius),
                    style: .continuous)
    }
}

/// Cut the moving shell out of the home grid. Glass can show the desktop
/// through this area without also showing a second layer of app icons.
struct FolderHomeMask: Shape {
    var shell: FolderShell?

    var animatableData: CGFloat {
        get { shell?.progress ?? 0 }
        set { shell?.progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard let shell else { return Path(rect) }
        return Path(rect).subtracting(shell.path(in: rect))
    }
}
