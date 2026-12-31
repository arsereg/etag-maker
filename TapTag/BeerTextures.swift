import SwiftUI

/// Pictures of foam and of a bubble, made once and then drawn on every frame.
@MainActor
enum BeerTextures {
    static let foamSlices = 24
    /// The foam's texture reaches this much further down than the foam, dissolving into the beer.
    static let foamReach = 1.75
    /// Two versions of the foam, cut into slices from left to right so it can bend with the surface.
    static let foam = [foamTexture(), foamTexture()]
    static let bubble = bubbleSprite()

    private static let foamSize = CGSize(width: 432, height: 32)

    private static func foamTexture() -> [Image] {
        let size = foamSize, solid = size.height / foamReach
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext, space = CGColorSpaceCreateDeviceRGB()
            let foam = UIColor(Theme.foam), shade = UIColor(Theme.wetFoam)
            // The body, which thins out toward the beer. It starts clear, so the solid foam's smooth edge shows.
            let body = CGGradient(colorsSpace: space, colors: [
                foam.withAlphaComponent(0).cgColor, foam.withAlphaComponent(0).cgColor, foam.cgColor, foam.cgColor,
                foam.withAlphaComponent(0.55).cgColor, foam.withAlphaComponent(0).cgColor,
            ] as CFArray, locations: [0, 0.06, 0.12, solid * 0.7 / size.height, solid / size.height, 1])!
            context.drawLinearGradient(body, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            // Thousands of tiny bubbles: fine at the top, coarser and sparser toward the beer.
            for _ in 0..<9000 {
                let y = Double.random(in: 3...size.height), depth = y / size.height
                let fade = min(1, (1 - depth) / 0.45)
                guard Double.random(in: 0...1) < pow(fade, 1.6) else { continue }
                let radius = 0.35 + depth * pow(Double.random(in: 0...1), 4) * 2.4 + .random(in: 0...0.3)
                let x = Double.random(in: 0...size.width)
                let circle = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                context.setFillColor(shade.withAlphaComponent((0.1 + 0.3 * depth) * fade).cgColor)
                context.fillEllipse(in: circle.offsetBy(dx: 0, dy: radius * 0.35))
                context.setFillColor(foam.withAlphaComponent(0.75 * fade).cgColor)
                context.fillEllipse(in: circle.insetBy(dx: radius * 0.1, dy: radius * 0.1))
            }
        }
        let pixels = image.cgImage!, width = pixels.width / foamSlices
        return (0..<foamSlices).map { index in
            Image(decorative: pixels.cropping(to: CGRect(x: index * width, y: 0, width: width, height: pixels.height))!, scale: 3)
        }
    }

    /// A bubble in beer is nearly clear: a soft dark rim, with light gathered at its bottom and a glint at its top.
    private static func bubbleSprite() -> Image {
        let size = 48.0
        let image = UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { renderer in
            let context = renderer.cgContext, space = CGColorSpaceCreateDeviceRGB()
            let center = CGPoint(x: size / 2, y: size / 2), white = UIColor.white, dark = UIColor(Theme.amber)
            context.addEllipse(in: CGRect(x: 0, y: 0, width: size, height: size))
            context.clip()
            func radial(_ colors: [UIColor], _ stops: [CGFloat], at point: CGPoint, radius: CGFloat) {
                let gradient = CGGradient(colorsSpace: space, colors: colors.map(\.cgColor) as CFArray, locations: stops)!
                context.drawRadialGradient(
                    gradient, startCenter: point, startRadius: 0, endCenter: point, endRadius: radius, options: []
                )
            }
            radial([dark.withAlphaComponent(0), dark.withAlphaComponent(0.1), dark.withAlphaComponent(0.6), dark.withAlphaComponent(0)],
                   [0, 0.6, 0.88, 1], at: center, radius: size / 2)
            radial([white.withAlphaComponent(0.75), white.withAlphaComponent(0)], [0, 1],
                   at: CGPoint(x: size * 0.54, y: size * 0.74), radius: size * 0.3)
            radial([white.withAlphaComponent(0.95), white.withAlphaComponent(0)], [0, 1],
                   at: CGPoint(x: size * 0.36, y: size * 0.28), radius: size * 0.15)
        }
        return Image(uiImage: image)
    }
}
