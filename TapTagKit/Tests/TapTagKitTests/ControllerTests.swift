import Foundation
import Testing
@testable import TapTagKit

@MainActor
final class ControllerTests {
    private var readers: [FakeReader] = []
    private let frame = Data(repeating: 0xFF, count: 6512)
    private var reader: FakeReader { readers.last! }

    private func controller(watchdog: @escaping () async -> Void = { try? await Task.sleep(for: .seconds(60)) }) -> WriteController {
        WriteController(
            makeReader: { let reader = FakeReader(); self.readers.append(reader); return reader },
            makeClock: { FakeTime().clock }, watchdog: watchdog
        )
    }

    private func tag(_ transport: FakeTransport = FakeTransport()) -> DetectedTag {
        DetectedTag(kind: .rev22) { transport }
    }

    private func settle(_ controller: WriteController) async {
        for _ in 0..<2000 where controller.isBusy { await Task.yield() }
    }

    private func failure(_ controller: WriteController) -> WriteFailure? {
        if case .failed(let failure) = controller.state { failure } else { nil }
    }

    @Test func successfulWrite() async {
        let controller = controller()
        controller.start(frame: frame)
        #expect(controller.state == .waitingForTag)
        #expect(reader.messages.first?.contains("keep it still") == true)
        reader.emit(.detected([tag()]))
        await settle(controller)
        #expect(controller.state == .succeeded)
        #expect(controller.lastWriteDuration != nil)
        #expect(reader.finished != nil && reader.failed == nil)
        #expect(reader.messages.contains("Sending label… 100%"))
        #expect(reader.messages.last?.contains("Keep holding") == true)
        // The session ending afterwards changes nothing.
        reader.emit(.ended(.cancelled))
        #expect(controller.state == .succeeded)
    }

    @Test func cancellingBeforeATagIsNotAnError() {
        let controller = controller()
        controller.start(frame: frame)
        reader.emit(.ended(.cancelled))
        #expect(controller.state == .idle)
    }

    @Test func noTagFound() {
        let controller = controller()
        controller.start(frame: frame)
        reader.emit(.ended(.timedOut))
        #expect(failure(controller)?.message.contains("No tag was found") == true)
    }

    @Test func severalTagsKeepLooking() async {
        let controller = controller(), transport = FakeTransport()
        controller.start(frame: frame)
        reader.emit(.detected([tag(transport), tag(transport)]))
        #expect(controller.state == .waitingForTag)
        #expect(reader.restarts == 1)
        #expect(reader.messages.last?.contains("More than one") == true)
        #expect(transport.sent.isEmpty)
        reader.emit(.detected([tag(transport)]))
        await settle(controller)
        #expect(controller.state == .succeeded)
    }

    @Test(arguments: [(TagKind.unknown, "supported Waveshare module"), (.originalWaveshare, "older Waveshare module")])
    func otherTagsAreLeftAlone(kind: TagKind, text: String) async {
        var connected = false
        let controller = controller()
        controller.start(frame: frame)
        reader.emit(.detected([DetectedTag(kind: kind) { connected = true; return FakeTransport() }]))
        await settle(controller)
        #expect(failure(controller)?.message.contains(text) == true)
        #expect(reader.failed != nil)
        #expect(!connected)
    }

    @Test func lostContactThenRetrySendsEverythingAgain() async {
        let controller = controller()
        let broken = FakeTransport { if $0 == 30 { throw TagGone() }; return FakeTransport.ok($0, $1) }
        controller.start(frame: frame)
        reader.emit(.detected([tag(broken)]))
        await settle(controller)
        let failed = failure(controller)
        #expect(failed?.message.contains("Contact with the tag was lost") == true)
        #expect(failed?.details.contains("Tag: Waveshare Rev2.2\nStep: sendImage\nLast reply: 90 00") == true)

        let working = FakeTransport()
        controller.retry()
        #expect(readers.count == 2)
        reader.emit(.detected([tag(working)]))
        await settle(controller)
        #expect(controller.state == .succeeded)
        #expect(working.sent.count == 51)
    }

    @Test func connectionFailure() async {
        let controller = controller()
        controller.start(frame: frame)
        reader.emit(.detected([DetectedTag(kind: .rev22) { throw TagGone() }]))
        await settle(controller)
        #expect(failure(controller)?.details.contains("Step: connect") == true)
    }

    @Test func sessionEndingMidWriteFails() async {
        let controller = controller()
        let stuck = FakeTransport()
        controller.start(frame: frame)
        reader.emit(.detected([DetectedTag(kind: .rev22) {
            try await Task.sleep(for: .milliseconds(50))
            return stuck
        }]))
        reader.emit(.ended(.cancelled))
        #expect(failure(controller)?.message.contains("cancelled before it finished") == true)
        try? await Task.sleep(for: .milliseconds(100))
        #expect(stuck.sent.isEmpty)
        #expect(failure(controller) != nil)
    }

    @Test func watchdogEndsAStuckCommand() async {
        let controller = controller(watchdog: { await Task.yield() })
        controller.start(frame: frame)
        reader.emit(.detected([DetectedTag(kind: .rev22) {
            try await Task.sleep(for: .milliseconds(200))
            return FakeTransport()
        }]))
        await settle(controller)
        #expect(failure(controller)?.message.contains("took too long") == true)
        #expect(reader.failed != nil)
        try? await Task.sleep(for: .milliseconds(250))
        #expect(failure(controller) != nil)
    }

    @Test func changedPassword() async {
        let controller = controller()
        controller.start(frame: frame)
        reader.emit(.detected([tag(FakeTransport { _, _ in hex("69 82") })]))
        await settle(controller)
        #expect(failure(controller)?.message.contains("password") == true)
        controller.reset()
        #expect(controller.state == .idle)
    }
}
