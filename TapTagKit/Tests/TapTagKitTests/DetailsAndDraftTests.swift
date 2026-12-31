import CoreGraphics
import Foundation
import Testing
@testable import TapTagKit

struct DetailsAndDraftTests {
    @Test func validDetails() {
        let details = BeerDetails(name: " Hop Lantern ", ibuText: "65", abvText: "6.8")
        #expect(details.isValid)
        #expect(details.trimmedName == "Hop Lantern")
        #expect(details.ibu == 65 && details.abvTenths == 68)
    }

    @Test(arguments: ["", "   ", "\n"]) func nameIsRequired(name: String) {
        #expect(!BeerDetails(name: name).isValid)
    }

    @Test func nameLength() {
        #expect(BeerDetails(name: String(repeating: "a", count: 40) + "  ").isValid)
        #expect(BeerDetails(name: String(repeating: "a", count: 41)).nameError != nil)
    }

    @Test func breweryAndStyle() {
        #expect(BeerDetails(name: "A", brewery: " North Pier ", style: "IPA").originParts == ["North Pier", "IPA"])
        #expect(BeerDetails(name: "A", brewery: "  ").originParts.isEmpty && BeerDetails(name: "A", brewery: "  ").isValid)
        let long = String(repeating: "a", count: 31)
        #expect(BeerDetails(name: "A", brewery: long).breweryError != nil && !BeerDetails(name: "A", brewery: long).isValid)
        #expect(BeerDetails(name: "A", style: long).styleError != nil && !BeerDetails(name: "A", style: long).isValid)
    }

    @Test func blankNumbersAreFine() {
        let details = BeerDetails(name: "A", ibuText: " ", abvText: "")
        #expect(details.isValid && details.ibu == nil && details.abvTenths == nil)
    }

    @Test(arguments: [("0", 0), ("999", 999), ("007", 7)]) func goodIBU(text: String, value: Int) {
        #expect(BeerDetails(ibuText: text).ibu == value)
    }

    @Test(arguments: ["1000", "-1", "6.5", "x", "٣", "99999999999999999999"]) func badIBU(text: String) {
        #expect(BeerDetails(ibuText: text).ibuError != nil)
    }

    @Test(arguments: [("6,8", 68), ("6.8", 68), ("0", 0), ("99.9", 999), ("5", 50), ("5.", 50)])
    func goodABV(text: String, tenths: Int) {
        #expect(BeerDetails(abvText: text).abvTenths == tenths)
    }

    @Test(arguments: ["120", "100", "6.85", "-1", "6.8%", ".", "1.2.3"]) func badABV(text: String) {
        #expect(BeerDetails(name: "A", abvText: text).abvError != nil)
        #expect(!BeerDetails(name: "A", abvText: text).isValid)
    }

    @Test func strengthParts() {
        #expect(BeerDetails(ibuText: "65", abvText: "6,8").strengthParts == ["6.8% ABV", "65 IBU"])
        #expect(BeerDetails(abvText: "5").strengthParts == ["5% ABV"])
        #expect(BeerDetails().strengthParts.isEmpty)
    }

    @Test func oldFlipSettingIsIgnored() {
        let suite = "flip-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "isFlipped")
        #expect(!DraftStore(defaults: defaults).load().isFlipped)
    }

    @Test func draftSurvivesReload() throws {
        let suite = "draft-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory.appending(path: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let store = DraftStore(defaults: defaults, directory: directory)
        #expect(store.load().logo == nil && !store.load().isFlipped && store.load().logoStyle == .lineArt)

        let details = BeerDetails(name: "Hop", brewery: "North Pier", style: "IPA", ibuText: "65", abvText: "6,8")
        store.save(details: details)
        store.save(logoStyle: .photo)
        store.save(isFlipped: true)
        store.save(step: 2)
        try store.save(logo: SampleImage.make().makeImage())
        let draft = DraftStore(defaults: defaults, directory: directory).load()
        #expect(draft.details == details)
        #expect(draft.logoStyle == .photo && draft.isFlipped && draft.step == 2 && !draft.isEmpty)
        #expect(draft.logo?.width == 176 && draft.logo?.height == 264)

        try store.save(logo: nil)
        try store.save(logo: nil)
        #expect(store.load().logo == nil)

        try store.save(logo: SampleImage.make().makeImage())
        try store.clear()
        #expect(store.load().isEmpty && store.load().step == 0 && store.load().isFlipped)
    }
}
