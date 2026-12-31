import Foundation
@testable import TapTagKit

func hex(_ text: String) -> Data {
    Data(text.split(separator: " ").map { UInt8($0, radix: 16)! })
}

struct TagGone: Error {}

/// Time that only moves when something sleeps or a command is sent.
@MainActor
final class FakeTime {
    var now: Duration = .zero
    var clock: WriterClock {
        WriterClock(now: { self.now }, sleep: { self.now += $0 })
    }
}

@MainActor
final class FakeTransport: TagTransport {
    private(set) var sent: [Data] = []
    private let time: FakeTime?
    private let reply: (Int, Data) throws -> Data

    /// `reply` gets the command's position and bytes.
    init(time: FakeTime? = nil, reply: @escaping (Int, Data) throws -> Data = FakeTransport.ok) {
        self.time = time
        self.reply = reply
    }

    /// The first poll, command 50, finds the module busy.
    nonisolated static func ok(_ index: Int, _ command: Data) -> Data {
        command[1] == 0x9B ? hex(index == 50 ? "01 90 00" : "00 90 00") : hex("90 00")
    }

    func send(_ command: Data) async throws -> Data {
        time?.now += .milliseconds(50)
        let index = sent.count
        sent.append(command)
        return try reply(index, command)
    }
}

@MainActor
final class FakeReader: TagReader {
    private(set) var messages: [String] = []
    private(set) var restarts = 0
    private(set) var finished: String?
    private(set) var failed: String?
    private var onEvent: ((TagReaderEvent) -> Void)?

    func begin(message: String, onEvent: @escaping @MainActor (TagReaderEvent) -> Void) {
        messages.append(message)
        self.onEvent = onEvent
    }
    func show(message: String) { messages.append(message) }
    func restartPolling() { restarts += 1 }
    func finish(message: String) { finished = message }
    func fail(message: String) { failed = message }
    func emit(_ event: TagReaderEvent) { onEvent?(event) }
}
