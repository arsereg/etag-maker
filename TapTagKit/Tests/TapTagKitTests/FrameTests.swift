import Foundation
import Testing
@testable import TapTagKit

struct FrameTests {
    private func bitmap(_ points: (Int, Int)...) -> Bitmap {
        var bitmap = Bitmap(width: 176, height: 264)
        for (x, y) in points { bitmap[x, y] = true }
        return bitmap
    }

    private func nonWhite(_ frame: Data) -> [Int: UInt8] {
        Dictionary(uniqueKeysWithValues: frame.enumerated().filter { $0.element != 0xFF }.map { ($0.offset, $0.element) })
    }

    @Test func blankLabelIsAllWhite() {
        let frame = FramePacker.pack(bitmap(), flipped: false)
        #expect(frame.count == 6512)
        #expect(nonWhite(frame).isEmpty)
    }

    @Test func cornersAreMostSignificantBitFirst() {
        #expect(nonWhite(FramePacker.pack(bitmap((0, 0)), flipped: false)) == [0: 0x7F])
        #expect(nonWhite(FramePacker.pack(bitmap((2, 0)), flipped: false)) == [0: 0xDF])
        #expect(nonWhite(FramePacker.pack(bitmap((175, 0)), flipped: false)) == [21: 0xFE])
        #expect(nonWhite(FramePacker.pack(bitmap((0, 263)), flipped: false)) == [5786: 0x7F])
        #expect(nonWhite(FramePacker.pack(bitmap((175, 263)), flipped: false)) == [5807: 0xFE])
    }

    @Test func flipTurnsWithoutMirroring() {
        #expect(nonWhite(FramePacker.pack(bitmap((175, 263)), flipped: true)) == [0: 0x7F])
        #expect(nonWhite(FramePacker.pack(bitmap((0, 0)), flipped: true)) == [5807: 0xFE])
        #expect(nonWhite(FramePacker.pack(bitmap((175, 0)), flipped: true)) == [5786: 0x7F])
    }

    @Test func hiddenRowsStayWhite() {
        var full = Bitmap(width: 176, height: 264)
        full.fill(x: 0..<176, y: 0..<264)
        for flipped in [false, true] {
            let frame = FramePacker.pack(full, flipped: flipped)
            #expect(frame.prefix(5808).allSatisfy { $0 == 0 })
            #expect(frame.suffix(704).allSatisfy { $0 == 0xFF })
        }
    }

    @Test func imageHasTheSamePixels() {
        let image = bitmap((3, 5)).makeImage()
        let context = GrayContext(width: 176, height: 264)
        context.cg.draw(image, in: CGRect(x: 0, y: 0, width: 176, height: 264))
        #expect(context.thresholded() == bitmap((3, 5)))
    }
}
