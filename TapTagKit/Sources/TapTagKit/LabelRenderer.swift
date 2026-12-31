import CoreGraphics
import CoreText
import Foundation

public struct LabelContent: Sendable {
    public var name: String
    public var brewery: String
    public var style: String
    public var ibu: Int?
    public var abvTenths: Int?
    public var logo: CGImage?
    public var logoStyle: LogoStyle

    public init(
        name: String, brewery: String = "", style: String = "", ibu: Int?, abvTenths: Int?, logo: CGImage?,
        logoStyle: LogoStyle = .lineArt
    ) {
        self.name = name
        self.brewery = brewery
        self.style = style
        self.ibu = ibu
        self.abvTenths = abvTenths
        self.logo = logo
        self.logoStyle = logoStyle
    }

    /// Invalid values are left off until they are corrected.
    public init(details: BeerDetails, logo: CGImage?, logoStyle: LogoStyle) {
        self.init(
            name: String(details.trimmedName.prefix(BeerDetails.maxNameLength)),
            brewery: details.brewery.trimmingCharacters(in: .whitespacesAndNewlines),
            style: details.style.trimmingCharacters(in: .whitespacesAndNewlines),
            ibu: details.ibu, abvTenths: details.abvTenths, logo: logo, logoStyle: logoStyle
        )
    }

    var abvText: String? {
        abvTenths.map { $0 % 10 == 0 ? "\($0 / 10)%" : "\($0 / 10).\($0 % 10)%" }
    }
}

/// Where everything goes, in pixels from the top left.
struct LabelLayout {
    struct Line {
        let line: CTLine
        let baseline: CGPoint
    }

    var logo: CGRect?
    var brewery: CGRect?
    var name: CGRect?
    var style: CGRect?
    var rule: CGRect?
    var stats: [CGRect] = []
    var nameLines: [Line] = []
    var originLines: [Line] = []
    var statLines: [Line] = []

    var areas: [CGRect] { [logo, brewery, name, style, rule].compactMap { $0 } + stats }
}

public enum LabelRenderer {
    private static let margin: CGFloat = 8
    private static let contentWidth = CGFloat(Panel.width) - 2 * margin
    private static let statsHeight: CGFloat = 48
    private static let maxNameLines = 3
    /// For the brewery or the style.
    private static let originHeight: CGFloat = 17
    /// Below this size, breaking inside a word beats shrinking further.
    private static let smallestUnbrokenSize = 12

    public static func render(_ content: LabelContent) -> Bitmap {
        let layout = layout(content)
        let context = GrayContext(width: Panel.width, height: Panel.height)
        context.cg.setShouldAntialias(false)
        let height = CGFloat(Panel.height)
        if let rule = layout.rule {
            context.cg.fill(CGRect(x: rule.minX, y: height - rule.maxY, width: rule.width, height: rule.height))
        }
        for line in layout.nameLines + layout.originLines + layout.statLines {
            context.cg.textPosition = CGPoint(x: line.baseline.x, y: height - line.baseline.y)
            CTLineDraw(line.line, context.cg)
        }
        var bitmap = context.thresholded()
        if let logo = content.logo, let area = layout.logo {
            let converted = Logo.convert(logo, fitting: area.size, style: content.logoStyle)
            bitmap.stamp(
                converted,
                x: Int(area.minX) + (Int(area.width) - converted.width) / 2,
                y: Int(area.minY) + (Int(area.height) - converted.height) / 2
            )
        }
        return bitmap
    }

    static func layout(_ content: LabelContent) -> LabelLayout {
        var layout = LabelLayout()
        var bottom = CGFloat(Panel.height) - margin

        let stats = [content.ibu.map { ("\($0)", "IBU") }, content.abvText.map { ($0, "ABV") }].compactMap { $0 }
        if !stats.isEmpty {
            addStats(stats, top: bottom - statsHeight, to: &layout)
            bottom -= statsHeight + 8
            layout.rule = CGRect(x: margin, y: bottom, width: contentWidth, height: 2)
            bottom -= 6
        }

        // The brewery, the name and the style go together. The logo gets the space above them.
        let hasLogo = content.logo != nil
        let breweryHeight = content.brewery.isEmpty ? 0 : originHeight
        let styleHeight = content.style.isEmpty ? 0 : originHeight
        let originHeights = breweryHeight + styleHeight
        if !content.name.isEmpty || originHeights > 0 {
            let available = bottom - margin
            // With more lines, a long name gives up some of its height to keep the logo large.
            let name = fitName(
                content.name, maxSize: hasLogo ? 40 : 60,
                maxHeight: hasLogo ? (originHeights > 0 ? 64 : 80) : available - originHeights
            )
            let nameHeight = name.lineHeight * CGFloat(name.lines.count)
            let blockHeight = nameHeight + originHeights
            let top = hasLogo ? bottom - blockHeight : (margin + (available - blockHeight) / 2).rounded()
            if breweryHeight > 0 {
                layout.brewery = addOrigin(content.brewery.uppercased(), top: top, to: &layout)
            }
            let nameTop = top + breweryHeight
            if !name.lines.isEmpty {
                layout.name = CGRect(x: margin, y: nameTop, width: contentWidth, height: nameHeight)
            }
            for (index, line) in name.lines.enumerated() {
                let baseline = nameTop + CGFloat(index) * name.lineHeight + name.ascent
                layout.nameLines.append(centered(line, in: margin...(margin + contentWidth), baseline: baseline))
            }
            if styleHeight > 0 {
                layout.style = addOrigin(content.style, top: nameTop + nameHeight, to: &layout)
            }
            bottom = top - 6
        }
        if hasLogo {
            layout.logo = CGRect(x: margin, y: margin, width: contentWidth, height: bottom - margin)
        }
        return layout
    }

    // MARK: Brewery and style

    /// One small line. Long text shrinks a little, and is then cut off with "…".
    private static func addOrigin(_ text: String, top: CGFloat, to layout: inout LabelLayout) -> CGRect {
        var size: CGFloat = 14
        while size > 11, width(makeLine(text, font: caption(size))) > contentWidth { size -= 1 }
        let full = makeLine(text, font: caption(size))
        let line = width(full) <= contentWidth ? full : CTLineCreateTruncatedLine(
            full, Double(contentWidth), .end, makeLine("\u{2026}", font: caption(size))
        ) ?? full
        layout.originLines.append(centered(line, in: margin...(margin + contentWidth), baseline: top + 13))
        return CGRect(x: margin, y: top, width: contentWidth, height: originHeight)
    }

    // MARK: IBU and ABV

    private static func addStats(_ stats: [(value: String, label: String)], top: CGFloat, to layout: inout LabelLayout) {
        let gap: CGFloat = 8
        let count = CGFloat(stats.count)
        let columnWidth = (contentWidth - gap * (count - 1)) / count
        // Both values use the same size: the largest at which each fits its column.
        var size: CGFloat = 36
        while size > 10, stats.contains(where: { width(makeLine($0.value, font: font(size))) > columnWidth }) {
            size -= 1
        }
        for (index, stat) in stats.enumerated() {
            let x = margin + CGFloat(index) * (columnWidth + gap)
            layout.stats.append(CGRect(x: x, y: top, width: columnWidth, height: statsHeight))
            layout.statLines.append(centered(
                makeLine(stat.value, font: font(size)), in: x...(x + columnWidth), baseline: top + 28
            ))
            layout.statLines.append(centered(
                makeLine(stat.label, font: caption(13)), in: x...(x + columnWidth), baseline: top + 45
            ))
        }
    }

    // MARK: Name

    private struct FittedName {
        let lines: [CTLine]
        let ascent: CGFloat
        let lineHeight: CGFloat
    }

    private static func fitName(_ name: String, maxSize: Int, maxHeight: CGFloat) -> FittedName {
        func attempt(_ size: Int, breakingWords: Bool) -> FittedName? {
            let font = font(CGFloat(size))
            guard let lines = wrap(name, font: font, breakingWords: breakingWords) else { return nil }
            let ascent = CTFontGetAscent(font).rounded(.up)
            let lineHeight = ascent + CTFontGetDescent(font).rounded(.up)
            guard lines.count <= maxNameLines, lineHeight * CGFloat(lines.count) <= maxHeight else { return nil }
            return FittedName(lines: lines, ascent: ascent, lineHeight: lineHeight)
        }
        for size in stride(from: maxSize, through: smallestUnbrokenSize, by: -1) {
            if let fitted = attempt(size, breakingWords: false) { return fitted }
        }
        for size in stride(from: maxSize, through: 3, by: -1) {
            if let fitted = attempt(size, breakingWords: true) { return fitted }
        }
        return attempt(2, breakingWords: true) ?? FittedName(lines: [], ascent: 0, lineHeight: 0)
    }

    /// Wraps the text to the content width. Returns nil if a word would have to be broken.
    private static func wrap(_ text: String, font: CTFont, breakingWords: Bool) -> [CTLine]? {
        let string = attributed(text, font: font)
        if !breakingWords {
            for word in text.split(whereSeparator: \.isWhitespace)
            where width(makeLine(String(word), font: font)) > contentWidth { return nil }
        }
        let typesetter = CTTypesetterCreateWithAttributedString(string)
        var lines: [CTLine] = []
        var start = 0
        while start < string.length {
            let length = max(1, CTTypesetterSuggestLineBreak(typesetter, start, Double(contentWidth)))
            lines.append(CTTypesetterCreateLine(typesetter, CFRange(location: start, length: length)))
            start += length
        }
        return lines
    }

    // MARK: Text helpers

    /// The slab serif is hard to read this small, so small text uses the system font.
    private static func caption(_ size: CGFloat) -> CTFont {
        CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil)!
    }

    private static func font(_ size: CGFloat) -> CTFont {
        LabelFont.make(size)
    }

    private static func attributed(_ text: String, font: CTFont) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ])
    }

    private static func makeLine(_ text: String, font: CTFont) -> CTLine {
        CTLineCreateWithAttributedString(attributed(text, font: font))
    }

    /// Width without trailing spaces, which wrapping leaves at line ends.
    private static func width(_ line: CTLine) -> CGFloat {
        CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line)
    }

    private static func centered(_ line: CTLine, in range: ClosedRange<CGFloat>, baseline: CGFloat) -> LabelLayout.Line {
        let x = (range.lowerBound + (range.upperBound - range.lowerBound - width(line)) / 2).rounded()
        return .init(line: line, baseline: CGPoint(x: x, y: baseline))
    }
}
