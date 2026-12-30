import CoreText
import Foundation

/// Gainsborough Serif, or a standard font if its file is missing (see Resources/README.md), for beer names and numbers on labels, and for headings in the app.
public enum LabelFont {
    public static let name = "GainsboroughSerif-Regular"

    /// Makes the font available by name. Safe to call from anywhere; it registers once.
    @discardableResult public static func register() -> Bool { isRegistered }

    private static let isRegistered: Bool = {
        guard let url = Bundle.module.url(forResource: "gainsborough-serif", withExtension: "otf", subdirectory: "Resources") else { return false }
        return CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }()

    static func make(_ size: CGFloat) -> CTFont {
        register()
        return CTFontCreateWithName(name as CFString, size, nil)
    }
}
