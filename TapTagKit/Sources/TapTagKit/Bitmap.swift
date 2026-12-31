import CoreGraphics
import Foundation

/// A pure black/white image, row by row from the top left.
public struct Bitmap: Equatable, Sendable {
    public let width: Int
    public let height: Int
    private var black: [Bool]

    /// Creates an all-white bitmap.
    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
        black = Array(repeating: false, count: width * height)
    }

    /// True where the pixel is black.
    public subscript(x: Int, y: Int) -> Bool {
        get { black[y * width + x] }
        set { black[y * width + x] = newValue }
    }

    public mutating func fill(x: Range<Int>, y: Range<Int>) {
        for row in y { for column in x { self[column, row] = true } }
    }

    /// The same picture with black and white swapped.
    public func inverted() -> Bitmap {
        var copy = self
        copy.black = black.map { !$0 }
        return copy
    }

    /// Black pixels of `other` are added at the given position.
    mutating func stamp(_ other: Bitmap, x: Int, y: Int) {
        for row in 0..<other.height {
            for column in 0..<other.width where other[column, row] {
                self[x + column, y + row] = true
            }
        }
    }

    /// The bitmap as an image with exactly one image pixel per bitmap pixel.
    public func makeImage() -> CGImage {
        let bytes = Data(black.map { $0 ? 0 : 255 })
        return CGImage(
            width: width, height: height,
            bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: CGDataProvider(data: bytes as CFData)!,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )!
    }
}

/// The 2.7" panel, held portrait.
public enum Panel {
    public static let width = 176
    public static let height = 264
    /// Rows in the Rev2.2 controller's memory. Only the highest 264 addresses are visible.
    static let controllerRows = 296
    static let bytesPerRow = width / 8
    public static let frameSize = controllerRows * bytesPerRow
}
