import Foundation
import Testing
@testable import TapTagKit

@MainActor
struct WriterTests {
    private let frame = Data((0..<6512).map { UInt8(truncatingIfNeeded: $0 &* 7) })

    /// The commands from design.md, decision 6.
    private var expected: [Data] {
        let setup = [
            "74 B1 00 00 08 00 11 22 33 44 55 66 77",
            "74 97 00 08 00", "74 97 01 08 00",
            "74 99 00 0D 01 01", "74 9A 00 0E 03 27 01 01",
            "74 99 00 0D 01 11", "74 9A 00 0E 01 01",
            "74 99 00 0D 01 44", "74 9A 00 0E 02 00 15",
            "74 99 00 0D 01 45", "74 9A 00 0E 04 27 01 00 00",
            "74 99 00 0D 01 3C", "74 9A 00 0E 01 01",
            "74 99 00 0D 01 18", "74 9A 00 0E 01 80",
            "74 99 00 0D 01 4E", "74 9A 00 0E 01 00",
            "74 99 00 0D 01 4F", "74 9A 00 0E 02 27 01",
            "74 99 00 0D 01 24",
        ].map(hex)
        var chunks: [Data] = []
        for index in 0..<26 {
            chunks.append(hex("74 9A 00 0E FA") + frame[(index * 250)..<((index + 1) * 250)])
        }
        chunks.append(hex("74 9A 00 0E 0C") + frame[6500..<6512])
        let refresh = ["74 99 00 0D 01 22", "74 9A 00 0E 01 F7", "74 99 00 0D 01 20", "74 9B 00 0F 01", "74 9B 00 0F 01"].map(hex)
        return setup + chunks + refresh
    }

    private func error(from transport: FakeTransport, _ time: FakeTime) async -> WriteError? {
        do {
            try await Rev22Writer(transport: transport, clock: time.clock).write(frame)
            return nil
        } catch { return error as? WriteError }
    }

    @Test func sendsTheDocumentedCommands() async throws {
        let time = FakeTime(), transport = FakeTransport(time: time)
        try await Rev22Writer(transport: transport, clock: time.clock).write(frame)
        #expect(transport.sent == expected)
        // 52 commands of 50 ms, plus pauses of 150 + 150 + 100 ms and 200 ms before each poll.
        #expect(time.now == .milliseconds(52 * 50 + 400 + 2 * 200))
    }

    @Test func progressNeverGoesBack() async throws {
        let time = FakeTime()
        var percents: [Int] = [], refreshes = 0
        try await Rev22Writer(transport: FakeTransport(time: time), clock: time.clock).write(frame) {
            switch $0 {
            case .sending(let percent):
                #expect(refreshes == 0)
                percents.append(percent)
            case .refreshing: refreshes += 1
            }
        }
        #expect(percents == percents.sorted())
        #expect(percents.first == 0 && percents.last == 100)
        #expect(refreshes == 1)
    }

    @Test func pollsUntilNoLongerBusy() async throws {
        let time = FakeTime()
        var polls = 0
        let transport = FakeTransport(time: time) { _, command in
            guard command[1] == 0x9B else { return hex("90 00") }
            polls += 1
            return polls < 4 ? hex("01 90 00") : hex("00 90 00")
        }
        try await Rev22Writer(transport: transport, clock: time.clock).write(frame)
        #expect(polls == 4)
    }

    @Test func finishesSoonAfterTheRefreshEnds() async throws {
        let time = FakeTime()
        var start: Duration?
        let transport = FakeTransport(time: time) { _, command in
            guard command[1] == 0x9B else { return hex("90 00") }
            if start == nil { start = time.now }
            return time.now - start! < .seconds(2) ? hex("01 90 00") : hex("00 90 00")
        }
        try await Rev22Writer(transport: transport, clock: time.clock).write(frame)
        #expect(time.now - start! <= .milliseconds(2250))
    }

    @Test func waitsLongEnoughWhenBusyIsNeverReported() async throws {
        let time = FakeTime()
        var firstPoll: Duration?
        let transport = FakeTransport(time: time) { _, command in
            guard command[1] == 0x9B else { return hex("90 00") }
            if firstPoll == nil { firstPoll = time.now }
            return hex("00 90 00")
        }
        try await Rev22Writer(transport: transport, clock: time.clock).write(frame)
        #expect(time.now - firstPoll! >= .milliseconds(5700))
    }

    @Test(arguments: [(0, WriteStep.unlock), (2, .reset), (4, .configure), (30, .sendImage), (47, .refresh)])
    func wrongReplyNamesStepAndBytes(index: Int, step: WriteStep) async {
        let time = FakeTime()
        let transport = FakeTransport(time: time) { $0 == index ? hex("69 82") : FakeTransport.ok($0, $1) }
        #expect(await error(from: transport, time)
            == WriteError(kind: .unexpectedReply, step: step, lastReply: hex("69 82")))
        #expect(transport.sent.count == index + 1)
    }

    @Test(arguments: [(0, WriteStep.unlock), (30, .sendImage), (50, .waitForRefresh)])
    func lostContactIsAFailureEvenDuringRefresh(index: Int, step: WriteStep) async {
        let time = FakeTime()
        let transport = FakeTransport(time: time) {
            if $0 == index { throw TagGone() }
            return FakeTransport.ok($0, $1)
        }
        let failure = await error(from: transport, time)
        #expect(failure?.kind == .lostContact)
        #expect(failure?.step == step)
        #expect(failure?.lastReply == (index == 0 ? nil : hex("90 00")))
    }

    @Test func endlessRefreshIsNotConfirmed() async {
        let time = FakeTime()
        let transport = FakeTransport(time: time) { _, command in
            command[1] == 0x9B ? hex("01 90 00") : hex("90 00")
        }
        #expect(await error(from: transport, time)
            == WriteError(kind: .refreshNotConfirmed, step: .waitForRefresh, lastReply: hex("01 90 00")))
        #expect(time.now >= .seconds(17) && time.now < .milliseconds(17_300))
    }

    @Test func slowSendingTimesOut() async {
        let time = FakeTime()
        let transport = FakeTransport { index, command in
            time.now += .seconds(1)
            return FakeTransport.ok(index, command)
        }
        let failure = await error(from: transport, time)
        #expect(failure?.kind == .timedOut)
        #expect(failure?.step != .waitForRefresh)
    }

    @Test func identifiesTags() {
        #expect(TagKind.iso7816(historicalBytes: hex("59 5A 52 43 4F 53 03 00")) == .rev22)
        #expect(TagKind.iso7816(historicalBytes: hex("59 5A 52")) == .unknown)
        #expect(TagKind.iso7816(historicalBytes: nil) == .unknown)
        #expect(TagKind.miFare(identifier: hex("57 53 44 5A 31 30 6D")) == .originalWaveshare)
        #expect(TagKind.miFare(identifier: hex("04 A2 24 5A 31 30 6D")) == .unknown)
    }
}
