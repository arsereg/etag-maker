import CoreGraphics
import Foundation

public struct LabelDraft {
    public var details = BeerDetails()
    public var logo: CGImage?
    public var logoStyle = LogoStyle.lineArt
    public var isFlipped = false
    /// The wizard step it was left at.
    public var step = 0

    public init() {}

    public var isEmpty: Bool { details == BeerDetails() && logo == nil }
}

/// Keeps the unfinished new label, and the flip option, between launches.
public struct DraftStore {
    /// Not "isFlipped": early versions saved that with the opposite meaning.
    private static let flipKey = "isTurned"

    private let defaults: UserDefaults
    private let logoURL: URL

    public init(
        defaults: UserDefaults = .standard,
        directory: URL = .applicationSupportDirectory
    ) {
        self.defaults = defaults
        logoURL = directory.appending(path: "logo.png")
    }

    public func load() -> LabelDraft {
        var draft = LabelDraft()
        draft.details = BeerDetails(
            name: defaults.string(forKey: "name") ?? "",
            brewery: defaults.string(forKey: "brewery") ?? "",
            style: defaults.string(forKey: "style") ?? "",
            ibuText: defaults.string(forKey: "ibu") ?? "",
            abvText: defaults.string(forKey: "abv") ?? ""
        )
        draft.logoStyle = defaults.string(forKey: "logoStyle").flatMap(LogoStyle.init) ?? .lineArt
        draft.isFlipped = defaults.bool(forKey: Self.flipKey)
        draft.step = defaults.integer(forKey: "step")
        draft.logo = (try? Data(contentsOf: logoURL)).flatMap(Logo.decode)
        return draft
    }

    public func save(details: BeerDetails) {
        defaults.set(details.name, forKey: "name")
        defaults.set(details.brewery, forKey: "brewery")
        defaults.set(details.style, forKey: "style")
        defaults.set(details.ibuText, forKey: "ibu")
        defaults.set(details.abvText, forKey: "abv")
    }

    public func save(logoStyle: LogoStyle) { defaults.set(logoStyle.rawValue, forKey: "logoStyle") }

    public func save(isFlipped: Bool) { defaults.set(isFlipped, forKey: Self.flipKey) }

    public func save(step: Int) { defaults.set(step, forKey: "step") }

    /// Forgets the unfinished label, but not the flip option.
    public func clear() throws {
        save(details: BeerDetails())
        save(logoStyle: .lineArt)
        save(step: 0)
        try save(logo: nil)
    }

    public func save(logo: CGImage?) throws {
        guard let logo else {
            if FileManager.default.fileExists(atPath: logoURL.path) {
                try FileManager.default.removeItem(at: logoURL)
            }
            return
        }
        guard let data = Logo.pngData(logo) else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(
            at: logoURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try data.write(to: logoURL, options: .atomic)
    }
}
