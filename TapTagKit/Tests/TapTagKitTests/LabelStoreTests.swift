import Foundation
import Testing
@testable import TapTagKit

struct LabelStoreTests {
    private let directory = FileManager.default.temporaryDirectory.appending(path: "labels-\(UUID())")

    private func label(_ name: String, usedAt: TimeInterval) -> StoredLabel {
        StoredLabel(
            details: BeerDetails(name: name, ibuText: "65", abvText: "6,8"), logo: nil, logoStyle: .lineArt,
            usedAt: Date(timeIntervalSinceReferenceDate: usedAt)
        )
    }

    @Test func savesEditsAndDeletes() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LabelStore(directory: directory)
        #expect(store.load().isEmpty)

        var old = label("Old", usedAt: 1)
        old.logo = SampleImage.make().makeImage()
        old.logoStyle = .photo
        let new = label("New", usedAt: 2)
        try store.save(old)
        try store.save(new)
        var loaded = LabelStore(directory: directory).load()
        #expect(loaded.map(\.id) == [new.id, old.id])
        #expect(loaded[1].details == old.details && loaded[1].logoStyle == .photo && loaded[1].writtenAt == nil)
        #expect(loaded[1].render() == old.render())

        old.details.name = "Older"
        old.logo = nil
        old.usedAt = Date(timeIntervalSinceReferenceDate: 3)
        old.writtenAt = old.usedAt
        try store.save(old)
        loaded = store.load()
        #expect(loaded.map(\.details.name) == ["Older", "New"])
        #expect(loaded[0].logo == nil && loaded[0].writtenAt == old.usedAt)

        try store.delete(old.id)
        #expect(store.load().map(\.id) == [new.id])
    }

    @Test func skipsUnreadableLabels() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LabelStore(directory: directory)
        let good = label("Good", usedAt: 1), broken = label("Broken", usedAt: 2)
        try store.save(good)
        try store.save(broken)
        let record = directory.appending(path: "\(broken.id.uuidString)/label.json")
        try Data("junk".utf8).write(to: record)
        #expect(store.load().map(\.id) == [good.id])
        #expect(FileManager.default.fileExists(atPath: record.path))
    }
}
