import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum LogoStyle: String, CaseIterable, Codable, Sendable {
    /// Solid black and white, for flat logos.
    case lineArt
    /// Simulates grays with dots, for photos.
    case photo
}

public enum Logo {
    static let maxPixelSize = 1024

    /// Decodes an image file upright, at most 1,024 pixels on its long side.
    public static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }

    public static func pngData(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data, UTType.png.identifier as CFString, 1, nil
        ) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// The largest size with the image's proportions that fits in the given area.
    static func fittedSize(of image: CGImage, in area: CGSize) -> (width: Int, height: Int) {
        let scale = min(area.width / CGFloat(image.width), area.height / CGFloat(image.height))
        return (
            max(1, min(Int(area.width), Int((CGFloat(image.width) * scale).rounded()))),
            max(1, min(Int(area.height), Int((CGFloat(image.height) * scale).rounded())))
        )
    }

    /// Fits the image in the area, on white, and reduces it to black and white.
    static func convert(_ image: CGImage, fitting area: CGSize, style: LogoStyle) -> Bitmap {
        let size = fittedSize(of: image, in: area)
        let context = GrayContext(width: size.width, height: size.height)
        context.cg.interpolationQuality = .high
        context.cg.draw(image, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        return style == .lineArt ? context.thresholded() : dithered(context)
    }

    /// Floyd–Steinberg error diffusion.
    private static func dithered(_ context: GrayContext) -> Bitmap {
        let (width, height) = (context.width, context.height)
        var gray = context.pixels.map(Float.init)
        var bitmap = Bitmap(width: width, height: height)
        for y in 0..<height {
            for x in 0..<width {
                let value = gray[y * width + x]
                let isBlack = value < 128
                bitmap[x, y] = isBlack
                let error = value - (isBlack ? 0 : 255)
                func spread(_ dx: Int, _ dy: Int, _ weight: Float) {
                    guard (0..<width).contains(x + dx), y + dy < height else { return }
                    gray[(y + dy) * width + x + dx] += error * weight / 16
                }
                spread(1, 0, 7)
                spread(-1, 1, 3)
                spread(0, 1, 5)
                spread(1, 1, 1)
            }
        }
        return bitmap
    }
}

/// An 8-bit gray drawing surface that starts out white.
struct GrayContext {
    let width: Int
    let height: Int
    let cg: CGContext

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        cg = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        )!
        cg.setFillColor(gray: 1, alpha: 1)
        cg.fill(CGRect(x: 0, y: 0, width: width, height: height))
        cg.setFillColor(gray: 0, alpha: 1)
    }

    /// Gray values, row by row from the top left.
    var pixels: [UInt8] {
        let count = width * height
        return Array(UnsafeBufferPointer(start: cg.data!.bindMemory(to: UInt8.self, capacity: count), count: count))
    }

    func thresholded() -> Bitmap {
        var bitmap = Bitmap(width: width, height: height)
        for (index, value) in pixels.enumerated() where value < 128 {
            bitmap[index % width, index / width] = true
        }
        return bitmap
    }
}
