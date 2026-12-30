@testable import TapTagKit

/// An image with no symmetry, so a test notices if it is turned, mirrored or shifted: a one-pixel frame, a filled top-left corner and an "F".
enum SampleImage {
    static func make() -> Bitmap {
        var bitmap = Bitmap(width: Panel.width, height: Panel.height)
        let (w, h) = (Panel.width, Panel.height)
        bitmap.fill(x: 0..<w, y: 0..<1)
        bitmap.fill(x: 0..<w, y: (h - 1)..<h)
        bitmap.fill(x: 0..<1, y: 0..<h)
        bitmap.fill(x: (w - 1)..<w, y: 0..<h)
        bitmap.fill(x: 0..<40, y: 0..<40)
        // The letter F.
        bitmap.fill(x: 58..<74, y: 80..<200)
        bitmap.fill(x: 58..<124, y: 80..<96)
        bitmap.fill(x: 58..<108, y: 130..<146)
        return bitmap
    }
}
