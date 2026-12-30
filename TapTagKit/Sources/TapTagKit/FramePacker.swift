import Foundation

public enum FramePacker {
    /// Packs a label into the bytes sent to a Rev2.2 board: 22-byte rows, most
    /// significant bit first, 1 = white, then white rows for hidden memory.
    /// `flipped` turns the image by 180°.
    public static func pack(_ bitmap: Bitmap, flipped: Bool) -> Data {
        precondition(bitmap.width == Panel.width && bitmap.height == Panel.height)
        var frame = Data(repeating: 0xFF, count: Panel.frameSize)
        for y in 0..<Panel.height {
            for x in 0..<Panel.width {
                let isBlack = flipped
                    ? bitmap[Panel.width - 1 - x, Panel.height - 1 - y]
                    : bitmap[x, y]
                if isBlack { frame[y * Panel.bytesPerRow + x / 8] &= ~(0x80 >> UInt8(x % 8)) }
            }
        }
        return frame
    }
}
