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

    @Test func negativeSwapsEveryPixelAndIsKept() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LabelStore(directory: directory)
        var label = label("Hop", usedAt: 1)
        let plain = label.render()
        label.isNegative = true
        try store.save(label)
        let negative = try #require(store.load().first).render()
        #expect((0..<264).allSatisfy { y in (0..<176).allSatisfy { x in negative[x, y] != plain[x, y] } })
        #expect(negative.inverted() == plain)
    }

    @Test func searchesNames() {
        let labels = [label("Hop Lantern", usedAt: 3), label("Nandú Ámbar", usedAt: 2), label("Hop Garden", usedAt: 1)]
        func names(_ query: String) -> [String] { labels.matching(query).map(\.details.name) }
        #expect(names("  ") == labels.map(\.details.name))
        #expect(names("hop") == ["Hop Lantern", "Hop Garden"])
        #expect(names("lan hop ") == ["Hop Lantern"])
        #expect(names("nandu ambar") == ["Nandú Ámbar"])
        #expect(names("65").isEmpty)
    }

    @Test func searchesAndSuggestsBreweriesAndStyles() {
        var labels = [label("Hop Lantern", usedAt: 4), label("Dark Harbor", usedAt: 3), label("Fog", usedAt: 2), label("Old", usedAt: 1)]
        (labels[0].details.brewery, labels[0].details.style) = ("North Pier", "West Coast IPA")
        (labels[1].details.brewery, labels[1].details.style) = ("Cervecería Sur", "Stout")
        (labels[2].details.brewery, labels[2].details.style) = ("north pier ", "Hazy IPA")
        #expect(labels.matching("ipa").map(\.details.name) == ["Hop Lantern", "Fog"])
        #expect(labels.matching("pier fog").map(\.details.name) == ["Fog"])
        #expect(labels.suggestions(for: \.brewery, typed: "") == ["North Pier", "Cervecería Sur"])
        #expect(labels.suggestions(for: \.brewery, typed: "cerveceria") == ["Cervecería Sur"])
        #expect(labels.suggestions(for: \.brewery, typed: "North Pier").isEmpty)
        #expect(labels.suggestions(for: \.style, typed: "ipa") == ["West Coast IPA", "Hazy IPA"])
    }

    @Test func readsLabelsFromBeforeNegatives() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let id = UUID(), folder = directory.appending(path: id.uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let record = #"{"details":{"name":"Old","ibuText":"65","abvText":"6.8"},"logoStyle":"lineArt","usedAt":1}"#
        try Data(record.utf8).write(to: folder.appending(path: "label.json"))
        let label = try #require(LabelStore(directory: directory).load().first)
        #expect(label.id == id && label.details.name == "Old" && !label.isNegative)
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
