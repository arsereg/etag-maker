import Foundation

/// Beer details as typed, with their validation.
public struct BeerDetails: Equatable, Codable, Sendable {
    public static let maxNameLength = 40
    public static let maxOriginLength = 30

    public var name: String
    public var brewery: String
    /// Such as "West Coast IPA".
    public var style: String
    public var ibuText: String
    public var abvText: String

    public init(name: String = "", brewery: String = "", style: String = "", ibuText: String = "", abvText: String = "") {
        self.name = name
        self.brewery = brewery
        self.style = style
        self.ibuText = ibuText
        self.abvText = abvText
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        name = try values.decode(String.self, forKey: .name)
        // Missing from labels stored by earlier versions.
        brewery = try values.decodeIfPresent(String.self, forKey: .brewery) ?? ""
        style = try values.decodeIfPresent(String.self, forKey: .style) ?? ""
        ibuText = try values.decode(String.self, forKey: .ibuText)
        abvText = try values.decode(String.self, forKey: .abvText)
    }

    public var trimmedName: String { trimmed(name) }

    /// The brewery and the style, without blank ones.
    public var originParts: [String] { [trimmed(brewery), trimmed(style)].filter { !$0.isEmpty } }

    /// The IBU value, or nil when blank or invalid.
    public var ibu: Int? {
        let text = ibuText.trimmingCharacters(in: .whitespaces)
        guard text.wholeMatch(of: /[0-9]+/) != nil, let value = Int(text), value <= 999 else { return nil }
        return value
    }

    /// Alcohol by volume in tenths of a percent, or nil when blank or invalid.
    public var abvTenths: Int? {
        let text = abvText.trimmingCharacters(in: .whitespaces)
        guard let match = text.wholeMatch(of: /([0-9]+)(?:[.,]([0-9]?))?/),
              let whole = Int(match.1), whole <= 99 else { return nil }
        return whole * 10 + (match.2.flatMap { Int($0) } ?? 0)
    }

    /// Such as "6.8% ABV" and "65 IBU", without blank values.
    public var strengthParts: [String] {
        let content = LabelContent(details: self, logo: nil, logoStyle: .lineArt)
        return [content.abvText.map { "\($0) ABV" }, content.ibu.map { "\($0) IBU" }].compactMap { $0 }
    }

    public var nameError: String? {
        trimmedName.count > Self.maxNameLength ? "Use \(Self.maxNameLength) characters or fewer." : nil
    }

    public var breweryError: String? { originError(brewery) }
    public var styleError: String? { originError(style) }

    public var ibuError: String? {
        isBlank(ibuText) || ibu != nil ? nil : "Enter a whole number from 0 to 999."
    }

    public var abvError: String? {
        isBlank(abvText) || abvTenths != nil ? nil : "Enter 0 to 99.9, with one decimal at most."
    }

    public var isValid: Bool {
        isNameStepValid && ibuError == nil && abvError == nil
    }

    /// Whether the name, brewery and style are fine.
    public var isNameStepValid: Bool {
        !trimmedName.isEmpty && nameError == nil && breweryError == nil && styleError == nil
    }

    private func originError(_ text: String) -> String? {
        trimmed(text).count > Self.maxOriginLength ? "Use \(Self.maxOriginLength) characters or fewer." : nil
    }

    private func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func isBlank(_ text: String) -> Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }
}
