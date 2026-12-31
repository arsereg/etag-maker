import CoreNFC
import TapTagKit
import XCTest
@testable import TapTag

/// Runs a whole write and checks that Core NFC accepts every command unchanged.
@MainActor
final class TransportTests: XCTestCase {
    private final class CheckingTransport: TagTransport {
        var count = 0
        func send(_ command: Data) async throws -> Data {
            count += 1
            let apdu = try ISO7816Transport.apdu(command)
            let bytes = [UInt8](command)
            XCTAssertEqual(apdu.instructionClass, 0x74)
            XCTAssertEqual(apdu.instructionCode, bytes[1])
            XCTAssertEqual([apdu.p1Parameter, apdu.p2Parameter], [bytes[2], bytes[3]])
            if bytes.count == 5 {
                XCTAssertNil(apdu.data.flatMap { $0.isEmpty ? nil : $0 })
                XCTAssertEqual(apdu.expectedResponseLength, bytes[4] == 0 ? 256 : Int(bytes[4]))
            } else {
                XCTAssertEqual(apdu.data, Data(bytes[5...]))
            }
            // Busy at the first poll, done at the second.
            return Data(bytes[1] == 0x9B ? [count == 51 ? 0x01 : 0x00, 0x90, 0x00] : [0x90, 0x00])
        }
    }

    func testEveryCommandIsAValidAPDU() async throws {
        let transport = CheckingTransport()
        let clock = WriterClock(now: { .zero }, sleep: { _ in })
        try await Rev22Writer(transport: transport, clock: clock)
            .write(FramePacker.pack(Bitmap(width: Panel.width, height: Panel.height), flipped: false))
        XCTAssertEqual(transport.count, 52)
    }

    func testRejectsBrokenCommand() {
        XCTAssertThrowsError(try ISO7816Transport.apdu(Data([0x74])))
    }
}

@MainActor
final class LabelModelTests: XCTestCase {
    private let suite = "model-\(UUID())"
    private var directory: URL { .temporaryDirectory.appending(path: suite) }

    override func tearDown() async throws {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeModel() -> LabelModel {
        LabelModel(
            store: LabelStore(directory: directory.appending(path: "labels")),
            drafts: DraftStore(defaults: UserDefaults(suiteName: suite)!, directory: directory),
            writer: WriteController(makeReader: { NFCTagReader() }), isNFCAvailable: true
        )
    }

    private func finishWizard(_ model: LabelModel) { for _ in WizardStep.allCases { model.nextStep() } }

    func testFlipChangesTheFrameButNotThePreview() throws {
        let model = makeModel()
        model.startNewLabel()
        model.details = BeerDetails(name: "Hop", ibuText: "65", abvText: "6.8")
        finishWizard(model)
        let id = try XCTUnwrap(model.labels.first?.id), preview = try XCTUnwrap(model.bitmaps[id])
        let frame = FramePacker.pack(preview, flipped: model.isFlipped)
        model.isFlipped = true
        XCTAssertEqual(model.bitmaps[id], preview)
        XCTAssertNotEqual(FramePacker.pack(preview, flipped: model.isFlipped), frame)
        XCTAssertTrue(makeModel().isFlipped)
    }

    func testUnreadableLogoKeepsTheOldOne() {
        let model = makeModel()
        model.startNewLabel()
        model.details.name = "Hop"
        let plain = model.wizardBitmap
        let label = LabelRenderer.render(LabelContent(name: "Logo", ibu: 65, abvTenths: nil, logo: nil))
        model.setLogo(from: label.makeImage().pngForTest)
        let logo = model.logo
        XCTAssertNotNil(logo)
        XCTAssertNotEqual(model.wizardBitmap, plain)
        model.setLogo(from: Data("junk".utf8))
        XCTAssertEqual(model.logoError, "That file couldn't be read as an image.")
        XCTAssertTrue(model.logo === logo)
        model.removeLogo()
        XCTAssertNil(model.logoError)
        XCTAssertEqual(model.wizardBitmap, plain)
    }

    func testStepsBlockInvalidValues() {
        let model = makeModel()
        model.startNewLabel()
        model.nextStep()
        XCTAssertEqual(model.screen, .wizard(.name))
        model.details.name = "Hop"
        model.nextStep()
        model.details.abvText = "120"
        model.nextStep()
        XCTAssertEqual(model.screen, .wizard(.strength))
        model.details.abvText = ""
        model.nextStep()
        XCTAssertEqual(model.screen, .wizard(.logo))
        XCTAssertTrue(model.labels.isEmpty)
    }

    func testEditingKeepsOneCopyAndLeavesTheDraftAlone() throws {
        let model = makeModel()
        model.startNewLabel()
        model.details.name = "Hop"
        finishWizard(model)
        let label = try XCTUnwrap(model.labels.first)
        XCTAssertFalse(model.hasDraft)

        model.startNewLabel()
        model.details.name = "Unfinished"
        model.closeWizard()
        XCTAssertTrue(model.hasDraft)

        model.edit(label)
        XCTAssertFalse(model.hasUnsavedEdits)
        model.details.name = "Dropped"
        XCTAssertTrue(model.hasUnsavedEdits)
        model.closeWizard()
        XCTAssertEqual(model.labels.map(\.details.name), ["Hop"])

        model.edit(label)
        model.details.name = "Hopper"
        finishWizard(model)
        XCTAssertEqual(model.labels.map(\.id), [label.id])

        let reopened = makeModel()
        XCTAssertEqual(reopened.labels.map(\.details.name), ["Hopper"])
        XCTAssertTrue(reopened.hasDraft)
        reopened.continueDraft()
        XCTAssertEqual(reopened.details.name, "Unfinished")
    }
}

private extension CGImage {
    var pngForTest: Data { UIImage(cgImage: self).pngData()! }
}
