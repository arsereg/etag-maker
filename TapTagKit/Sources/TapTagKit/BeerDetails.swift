import Foundation

/// Beer details as typed, with their validation.
public struct BeerDetails: Equatable, Codable, Sendable {
    public static let maxNameLength = 40

    public var name: String
    public var ibuText: String
    public var abvText: String

    public init(name: String = "", ibuText: String = "", abvText: String = "") {
        self.name = name
        self.ibuText = ibuText
        self.abvText = abvText
    }

    public var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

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

    public var ibuError: String? {
        isBlank(ibuText) || ibu != nil ? nil : "Enter a whole number from 0 to 999."
    }

    public var abvError: String? {
        isBlank(abvText) || abvTenths != nil ? nil : "Enter 0 to 99.9, with one decimal at most."
    }

    public var isValid: Bool {
        !trimmedName.isEmpty && nameError == nil && ibuError == nil && abvError == nil
    }

    private func isBlank(_ text: String) -> Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }
}
