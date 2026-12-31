import CoreGraphics
import CoreText
import Foundation
import Testing
@testable import TapTagKit

private func image(_ width: Int, _ height: Int, draw: (CGContext) -> Void) -> CGImage {
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    draw(context)
    return context.makeImage()!
}

private func filled(_ width: Int, _ height: Int, gray: CGFloat = 0) -> CGImage {
    image(width, height) {
        $0.setFillColor(gray: gray, alpha: 1)
        $0.fill(CGRect(x: 0, y: 0, width: width, height: height))
    }
}

/// A black hop-like shape on a transparent background.
private let sampleLogo = image(400, 400) {
    $0.setFillColor(red: 0.1, green: 0.3, blue: 0.1, alpha: 1)
    $0.fillEllipse(in: CGRect(x: 60, y: 20, width: 280, height: 300))
    $0.fill(CGRect(x: 190, y: 300, width: 20, height: 90))
    $0.setBlendMode(.clear)
    for y in stride(from: 60, to: 300, by: 60) {
        $0.fill(CGRect(x: 80, y: y, width: 240, height: 8))
    }
}

private func blackCount(_ bitmap: Bitmap) -> Int {
    (0..<bitmap.height).reduce(0) { sum, y in sum + (0..<bitmap.width).filter { bitmap[$0, y] }.count }
}

struct LogoTests {
    private let area = CGSize(width: 160, height: 100)

    @Test(arguments: LogoStyle.allCases) func transparentIsWhite(style: LogoStyle) {
        let empty = image(50, 50) { _ in }
        #expect(blackCount(Logo.convert(empty, fitting: area, style: style)) == 0)
    }

    @Test func wideAndTallKeepProportions() {
        let wide = Logo.convert(filled(400, 100), fitting: area, style: .lineArt)
        #expect(wide.width == 160 && wide.height == 40 && blackCount(wide) == 6400)
        let tall = Logo.convert(filled(100, 400), fitting: area, style: .lineArt)
        #expect(tall.width == 25 && tall.height == 100)
        let sliver = Logo.convert(filled(1000, 1), fitting: area, style: .photo)
        #expect(sliver.width == 160 && sliver.height == 1)
    }

    @Test func gradient() {
        let gradient = image(160, 100) { context in
            for x in 0..<160 {
                context.setFillColor(gray: CGFloat(x) / 159, alpha: 1)
                context.fill(CGRect(x: x, y: 0, width: 1, height: 100))
            }
        }
        let solid = Logo.convert(gradient, fitting: area, style: .lineArt)
        // One clean edge per row.
        for y in 0..<100 {
            #expect((1..<160).filter { solid[$0, y] != solid[$0 - 1, y] }.count == 1)
        }
        let dots = Logo.convert(gradient, fitting: area, style: .photo)
        let quarters = (0..<4).map { quarter in
            (0..<100).reduce(0) { sum, y in sum + (quarter * 40..<(quarter + 1) * 40).filter { dots[$0, y] }.count }
        }
        #expect(quarters == quarters.sorted(by: >))
        #expect(quarters[1] > 400 && quarters[1] < 3600)
    }

    @Test func keepsImageUpright() {
        // Black top half; Core Graphics counts y from the bottom.
        let topHeavy = image(100, 100) {
            $0.setFillColor(gray: 0, alpha: 1)
            $0.fill(CGRect(x: 0, y: 50, width: 100, height: 50))
        }
        let result = Logo.convert(topHeavy, fitting: CGSize(width: 100, height: 100), style: .lineArt)
        #expect(result[50, 10] && !result[50, 90])
    }

    @Test func decodeLimitsSizeAndRejectsJunk() throws {
        #expect(Logo.decode(Data("not an image".utf8)) == nil)
        let decoded = Logo.decode(try #require(Logo.pngData(filled(3000, 1500))))
        #expect(decoded?.width == 1024 && decoded?.height == 512)
    }
}

struct LabelTests {
    static let cases: [(String, LabelContent)] = [
        ("all", .init(name: "Hop Lantern", ibu: 65, abvTenths: 68, logo: sampleLogo)),
        ("no-logo", .init(name: "Hop Lantern", ibu: 65, abvTenths: 68, logo: nil)),
        ("no-ibu", .init(name: "Hop Lantern", ibu: nil, abvTenths: 50, logo: sampleLogo)),
        ("no-abv", .init(name: "Hop Lantern", ibu: 65, abvTenths: nil, logo: sampleLogo)),
        ("no-stats", .init(name: "Hop Lantern", ibu: nil, abvTenths: nil, logo: sampleLogo)),
        ("long-name", .init(name: "Barrel Aged Imperial Stout with Vanilla!", ibu: 999, abvTenths: 999, logo: sampleLogo)),
        ("long-word", .init(name: String(repeating: "W", count: 40), ibu: 5, abvTenths: 5, logo: sampleLogo)),
        ("photo", .init(name: "Ñandú Ámbar", ibu: 20, abvTenths: 45, logo: sampleLogo, logoStyle: .photo)),
        ("origin", .init(name: "Hop Lantern", brewery: "North Pier Brewing", style: "West Coast IPA", ibu: 65, abvTenths: 68, logo: sampleLogo)),
        ("origin-no-logo", .init(name: "Hop Lantern", brewery: "North Pier Brewing", style: "West Coast IPA", ibu: 65, abvTenths: 68, logo: nil)),
        ("style-only", .init(name: "Hop", style: "Jalapeño Gose", ibu: 5, abvTenths: 45, logo: sampleLogo)),
        ("long-origin", .init(
            name: "Barrel Aged Imperial Stout with Vanilla!", brewery: "Wild Mountain Brewing Company W",
            style: "Double Dry Hopped New England", ibu: 999, abvTenths: 999, logo: sampleLogo
        )),
    ]

    @Test(arguments: cases.indices) func matchesReference(index: Int) throws {
        let (name, content) = Self.cases[index]
        let bitmap = LabelRenderer.render(content)
        if let directory = ProcessInfo.processInfo.environment["RECORD_REFERENCES"] {
            try Logo.pngData(bitmap.makeImage())!.write(to: URL(filePath: directory).appending(path: "\(name).png"))
            return
        }
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "References"))
        let reference = try #require(Logo.decode(Data(contentsOf: url)))
        let context = GrayContext(width: 176, height: 264)
        context.cg.draw(reference, in: CGRect(x: 0, y: 0, width: 176, height: 264))
        let expected = context.thresholded()
        let different = (0..<264).reduce(0) { sum, y in
            sum + (0..<176).filter { bitmap[$0, y] != expected[$0, y] }.count
        }
        // The system font changes slightly between OS versions.
        #expect(different < 400, "\(different) pixels differ from \(name).png")
    }

    @Test(arguments: cases.indices) func nothingIsClippedOrOverlaps(index: Int) {
        let content = Self.cases[index].1
        let bitmap = LabelRenderer.render(content)
        #expect(bitmap.width == 176 && bitmap.height == 264)

        let layout = LabelRenderer.layout(content)
        let canvas = CGRect(x: 0, y: 0, width: 176, height: 264)
        for (i, area) in layout.areas.enumerated() {
            #expect(canvas.contains(area) && area.width > 0 && area.height > 0)
            for other in layout.areas.dropFirst(i + 1) { #expect(!area.intersects(other)) }
        }
        func ink(_ line: LabelLayout.Line) -> CGRect {
            let bounds = CTLineGetBoundsWithOptions(line.line, .useGlyphPathBounds)
            return CGRect(
                x: line.baseline.x + bounds.minX, y: line.baseline.y - bounds.maxY,
                width: bounds.width, height: bounds.height
            )
        }
        for line in layout.nameLines {
            #expect(layout.name!.insetBy(dx: -1.5, dy: -1).contains(ink(line)))
        }
        for line in layout.originLines {
            #expect([layout.brewery, layout.style].contains { $0?.insetBy(dx: -1.5, dy: -1).contains(ink(line)) == true })
        }
        #expect(layout.originLines.count == [content.brewery, content.style].filter { !$0.isEmpty }.count)
        if let logo = layout.logo { #expect(logo.height >= 70 && logo.minY == 8, "The logo is first and stays large") }
        for line in layout.statLines {
            #expect(layout.stats.contains { $0.insetBy(dx: -1.5, dy: -1).contains(ink(line)) })
        }
        let shown = layout.nameLines.reduce(0) { $0 + CTLineGetStringRange($1.line).length }
        #expect(shown == content.name.utf16.count)
        #expect(layout.stats.count == [content.ibu, content.abvTenths].compactMap { $0 }.count)
    }

    @Test func removingTheLogoEnlargesTheName() {
        let with = LabelRenderer.layout(Self.cases[0].1), without = LabelRenderer.layout(Self.cases[1].1)
        #expect(without.logo == nil)
        #expect(without.name!.height > with.name!.height)
    }

    @Test func usesTheLabelFont() {
        #expect(LabelFont.register())
        #expect(CTFontCopyPostScriptName(LabelFont.make(20)) as String == LabelFont.name)
    }

    @Test func emptyLabelIsBlank() {
        let bitmap = LabelRenderer.render(.init(name: "", ibu: nil, abvTenths: nil, logo: nil))
        #expect(blackCount(bitmap) == 0)
    }
}
