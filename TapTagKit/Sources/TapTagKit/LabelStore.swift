import CoreGraphics
import Foundation

/// A finished label that can be written again.
public struct StoredLabel: Identifiable {
    public let id: UUID
    public var details: BeerDetails
    public var logo: CGImage?
    public var logoStyle: LogoStyle
    /// When it was last created, edited or written.
    public var usedAt: Date
    public var writtenAt: Date?

    public init(
        id: UUID = UUID(), details: BeerDetails, logo: CGImage?, logoStyle: LogoStyle,
        usedAt: Date = .now, writtenAt: Date? = nil
    ) {
        self.id = id
        self.details = details
        self.logo = logo
        self.logoStyle = logoStyle
        self.usedAt = usedAt
        self.writtenAt = writtenAt
    }

    public func render() -> Bitmap {
        LabelRenderer.render(LabelContent(details: details, logo: logo, logoStyle: logoStyle))
    }
}

/// Keeps finished labels on disk: one folder each, with `label.json` and an optional `logo.png`.
public struct LabelStore {
    private struct Record: Codable {
        var details: BeerDetails
        var logoStyle: LogoStyle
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
                logoStyle: record.logoStyle, usedAt: record.usedAt, writtenAt: record.writtenAt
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
            details: label.details, logoStyle: label.logoStyle, usedAt: label.usedAt, writtenAt: label.writtenAt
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
