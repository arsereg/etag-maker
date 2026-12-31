import Foundation

/// Time as the writer sees it; tests replace it.
@MainActor
public struct WriterClock {
    var now: () -> Duration
    var sleep: (Duration) async throws -> Void

    public init(now: @escaping () -> Duration, sleep: @escaping (Duration) async throws -> Void) {
        self.now = now
        self.sleep = sleep
    }

    public static var continuous: WriterClock {
        let start = ContinuousClock.now
        return WriterClock(now: { ContinuousClock.now - start }, sleep: { try await Task.sleep(for: $0) })
    }
}

/// Writes a frame to a Waveshare 2.7" Rev2.2 board. `0x74` APDUs drive the panel
/// controller directly, and every reply ends in `90 00`. See design.md, decision 6.
@MainActor
public final class Rev22Writer {
    /// iOS ends a tag connection after about 20 s; stop before that.
    static let timeLimit: Duration = .seconds(17)
    /// Long enough for any refresh, for a module that never reports being busy.
    static let longestRefresh: Duration = .seconds(6)
    private static let chunkSize = 250
    private static let unlockKey: [UInt8] = [0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77]

    private let transport: any TagTransport
    private let clock: WriterClock
    private let deadline: Duration
    public private(set) var step = WriteStep.unlock
    public private(set) var lastReply: Data?

    /// The time limit starts here, so create the writer when connecting is done.
    public init(transport: any TagTransport, clock: WriterClock = .continuous) {
        self.transport = transport
        self.clock = clock
        deadline = clock.now() + Self.timeLimit
    }

    /// Returns only once the module reports that its refresh has finished.
    public func write(_ frame: Data, onProgress: (WriteProgress) -> Void = { _ in }) async throws {
        precondition(frame.count == Panel.frameSize)
        let lastRow = UInt8((Panel.controllerRows - 1) & 0xFF)
        let lastRowHigh = UInt8((Panel.controllerRows - 1) >> 8)

        step = .unlock
        try await sendOK([0x74, 0xB1, 0x00, 0x00, UInt8(Self.unlockKey.count)] + Self.unlockKey)

        step = .reset
        for level: UInt8 in [0x00, 0x01] {
            try await sendOK([0x74, 0x97, level, 0x08, 0x00])
            try await clock.sleep(.milliseconds(150))
        }

        step = .configure
        try await set(0x01, [lastRow, lastRowHigh, 0x01])          // gate count
        try await set(0x11, [0x01])                                // x up, y down
        try await set(0x44, [0x00, UInt8(Panel.bytesPerRow - 1)])  // x window
        try await set(0x45, [lastRow, lastRowHigh, 0x00, 0x00])    // y window
        try await set(0x3C, [0x01])                                // border
        try await set(0x18, [0x80])                                // internal temperature sensor
        try await set(0x4E, [0x00])                                // x cursor
        try await set(0x4F, [lastRow, lastRowHigh])                // y cursor
        try await clock.sleep(.milliseconds(100))

        step = .sendImage
        onProgress(.sending(percent: 0))
        try await select(0x24)
        for start in stride(from: 0, to: frame.count, by: Self.chunkSize) {
            let end = min(start + Self.chunkSize, frame.count)
            try await writeData([UInt8](frame[frame.startIndex + start..<frame.startIndex + end]))
            onProgress(.sending(percent: end * 100 / frame.count))
        }

        step = .refresh
        try await set(0x22, [0xF7])
        try await select(0x20)
        onProgress(.refreshing)

        step = .waitForRefresh
        let refreshStart = clock.now()
        var wasBusy = false
        while true {
            try await clock.sleep(.milliseconds(200))
            let reply = try await send([0x74, 0x9B, 0x00, 0x0F, 0x01])
            // Anything but a clear answer keeps polling until the time limit.
            guard Self.isOK(reply), reply.count >= 3 else { continue }
            if reply.first == 0x01 {
                wasBusy = true
            } else if wasBusy || clock.now() - refreshStart >= Self.longestRefresh {
                // "Not busy" only means "done" once the refresh was seen running.
                return
            }
        }
    }

    private func set(_ register: UInt8, _ values: [UInt8]) async throws {
        try await select(register)
        try await writeData(values)
    }

    private func select(_ register: UInt8) async throws {
        try await sendOK([0x74, 0x99, 0x00, 0x0D, 0x01, register])
    }

    private func writeData(_ bytes: [UInt8]) async throws {
        try await sendOK([0x74, 0x9A, 0x00, 0x0E, UInt8(bytes.count)] + bytes)
    }

    private func sendOK(_ command: [UInt8]) async throws {
        let reply = try await send(command)
        guard Self.isOK(reply) else {
            throw WriteError(kind: .unexpectedReply, step: step, lastReply: reply)
        }
    }

    private func send(_ command: [UInt8]) async throws -> Data {
        guard clock.now() < deadline else {
            let kind: WriteError.Kind = step == .waitForRefresh ? .refreshNotConfirmed : .timedOut
            throw WriteError(kind: kind, step: step, lastReply: lastReply)
        }
        do {
            let reply = try await transport.send(Data(command))
            lastReply = reply
            return reply
        } catch {
            throw WriteError(
                kind: .lostContact, step: step, lastReply: lastReply, reason: error.localizedDescription
            )
        }
    }

    private static func isOK(_ reply: Data) -> Bool {
        reply.suffix(2).elementsEqual([0x90, 0x00])
    }
}
