import CoreGraphics
import Foundation

/// A finished label that can be written again.
public struct StoredLabel: Identifiable {
    public let id: UUID
    public var details: BeerDetails
    public var logo: CGImage?
    public var logoStyle: LogoStyle
    /// White on black.
    public var isNegative: Bool
    /// When it was last created, edited or written.
    public var usedAt: Date
    public var writtenAt: Date?

    public init(
        id: UUID = UUID(), details: BeerDetails, logo: CGImage?, logoStyle: LogoStyle, isNegative: Bool = false,
        usedAt: Date = .now, writtenAt: Date? = nil
    ) {
        self.id = id
        self.details = details
        self.logo = logo
        self.logoStyle = logoStyle
        self.isNegative = isNegative
        self.usedAt = usedAt
        self.writtenAt = writtenAt
    }

    public func render() -> Bitmap {
        let bitmap = LabelRenderer.render(LabelContent(details: details, logo: logo, logoStyle: logoStyle))
        return isNegative ? bitmap.inverted() : bitmap
    }
}

extension [StoredLabel] {
    /// The labels with every word of the query in their name, brewery or style, in the same order.
    /// Capitals and accents don't matter.
    public func matching(_ query: String) -> [StoredLabel] {
        let words = query.split(whereSeparator: \.isWhitespace)
        return filter { label in
            let text = ([label.details.name] + label.details.originParts).joined(separator: "\n")
            return words.allSatisfy { text.localizedStandardContains($0) }
        }
    }

    /// Values used before that contain what is typed so far, in the order of the labels.
    public func suggestions(for value: KeyPath<BeerDetails, String>, typed: String) -> [String] {
        let typed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen: Set<String> = [typed.lowercased()]
        return map { $0.details[keyPath: value].trimmingCharacters(in: .whitespacesAndNewlines) }.filter {
            !$0.isEmpty && (typed.isEmpty || $0.localizedStandardContains(typed)) && seen.insert($0.lowercased()).inserted
        }
    }
}

/// Keeps finished labels on disk: one folder each, with `label.json` and an optional `logo.png`.
public struct LabelStore {
    private struct Record: Codable {
        var details: BeerDetails
        var logoStyle: LogoStyle
        /// Missing from labels stored by earlier versions.
        var isNegative: Bool?
        var usedAt: Date
        var writtenAt: Date?
    }

    private let directory: URL
    private let files = FileManager.default

    public init(directory: URL = .applicationSupportDirectory.appending(path: "labels")) {
        self.directory = directory
    }

    /// All readable labels, most recently used first.
    public func load() -> [StoredLabel] {
        let names = (try? files.contentsOfDirectory(atPath: directory.path)) ?? []
        return names.compactMap { name -> StoredLabel? in
            guard let id = UUID(uuidString: name),
                  let data = try? Data(contentsOf: recordURL(id)),
                  let record = try? JSONDecoder().decode(Record.self, from: data) else { return nil }
            return StoredLabel(
                id: id, details: record.details,
                logo: (try? Data(contentsOf: logoURL(id))).flatMap(Logo.decode),
                logoStyle: record.logoStyle, isNegative: record.isNegative ?? false,
                usedAt: record.usedAt, writtenAt: record.writtenAt
            )
        }
        .sorted { $0.usedAt > $1.usedAt }
    }

    /// Adds the label, or replaces the one with the same id.
    public func save(_ label: StoredLabel) throws {
        try files.createDirectory(at: folder(label.id), withIntermediateDirectories: true)
        if let logo = label.logo {
            guard let data = Logo.pngData(logo) else { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: logoURL(label.id), options: .atomic)
        } else if files.fileExists(atPath: logoURL(label.id).path) {
            try files.removeItem(at: logoURL(label.id))
        }
        let record = Record(
            details: label.details, logoStyle: label.logoStyle, isNegative: label.isNegative,
            usedAt: label.usedAt, writtenAt: label.writtenAt
        )
        try JSONEncoder().encode(record).write(to: recordURL(label.id), options: .atomic)
    }

    public func delete(_ id: UUID) throws {
        try files.removeItem(at: folder(id))
    }

    private func folder(_ id: UUID) -> URL { directory.appending(path: id.uuidString) }
    private func recordURL(_ id: UUID) -> URL { folder(id).appending(path: "label.json") }
    private func logoURL(_ id: UUID) -> URL { folder(id).appending(path: "logo.png") }
}
