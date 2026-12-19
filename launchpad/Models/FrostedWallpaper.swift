import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

/// The rendered pixels are shared by the launcher and the settings preview.
/// Keep the original pixels on disk so repeated loads never accumulate blur.
struct FrostedWallpaper: Sendable {
    let image: CGImage
    let brightness: Double

    // Scale with the original photograph, independent of window/backing scale.
    // At 1440 × 775 this gives roughly 6 pt of softness on a 16:9 wallpaper.
    static func sigma(width: Int, height: Int) -> Double {
        Double(min(width, height)) * 0.0075
    }

    struct Tone: Equatable {
        let dimming: Double
        let whiteLabels: Bool

        init(brightness: Double, scheme: ColorScheme, contrast: ColorSchemeContrast) {
            if contrast == .increased {
                dimming = 0.62
                whiteLabels = true
            } else {
                let level = min(1, max(0, brightness))
                dimming = scheme == .dark ? 0.14 + 0.14 * level : 0.04 + 0.08 * level
                whiteLabels = level * (1 - dimming) < 0.51
            }
        }
    }
}

extension EnvironmentValues {
    @Entry var wallpaperBrightness: Double?
}

extension WallpaperStore {
    /// Run once on the image store's actor. Extending the edge pixels keeps
    /// the corners opaque without zooming in to hide a transparent blur fringe.
    func prepare(_ source: CGImage) -> FrostedWallpaper {
        let raw = CIImage(cgImage: source)
        // Measure the same opaque pixels that we display, even for transparent PNGs.
        let matte = CIImage(color: CIColor(red: 0.18, green: 0.18, blue: 0.18))
        let input = raw.composited(over: matte.cropped(to: raw.extent))
        let sigma = FrostedWallpaper.sigma(width: source.width, height: source.height)
        let filtered = input.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: input.extent)
        let image = context.createCGImage(filtered, from: input.extent) ?? source

        let average = CIFilter.areaAverage()
        average.inputImage = input
        average.extent = input.extent
        var brightness = 0.45
        if let sample = average.outputImage {
            var rgba = [UInt8](repeating: 0, count: 4)
            context.render(sample, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                           format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
            brightness = (0.2126 * Double(rgba[0]) + 0.7152 * Double(rgba[1]) + 0.0722 * Double(rgba[2])) / 255
        }
        return FrostedWallpaper(image: image, brightness: brightness)
    }
}
