import Foundation
import Observation

public struct DetectedTag {
    public let kind: TagKind
    let connect: @MainActor () async throws -> any TagTransport

    public init(kind: TagKind, connect: @escaping @MainActor () async throws -> any TagTransport) {
        self.kind = kind
        self.connect = connect
    }
}

public enum TagReaderEvent {
    public enum EndReason: Equatable {
        case cancelled
        /// The system gave up looking for a tag, or ended the session.
        case timedOut
        case other(String)
    }

    case detected([DetectedTag])
    case ended(EndReason)
}

/// The system's NFC prompt. One reader serves one write.
@MainActor
public protocol TagReader: AnyObject {
    func begin(message: String, onEvent: @escaping @MainActor (TagReaderEvent) -> Void)
    func show(message: String)
    func restartPolling()
    func finish(message: String)
    func fail(message: String)
}

public struct WriteFailure: Equatable, Sendable {
    public let message: String
    /// Technical details for troubleshooting. Never contains image data.
    public let details: String
}

/// Runs a write from the user's tap to a confirmed refresh or a failure.
@MainActor
@Observable
public final class WriteController {
    public enum State: Equatable, Sendable {
        case idle
        case waitingForTag
        case writing(percent: Int)
        case refreshing
        case succeeded
        case failed(WriteFailure)
    }

    public private(set) var state = State.idle
    /// How long the last successful write took, from connection to confirmation.
    public private(set) var lastWriteDuration: Duration?

    private let makeReader: () -> any TagReader
    private let makeClock: () -> WriterClock
    private let watchdog: () async -> Void
    private var reader: (any TagReader)?
    private var frame: Data?
    private var writer: Rev22Writer?
    private var tagKind: TagKind?
    private var isHandlingTag = false
    /// Changes when a write ends, so late callbacks from it are ignored.
    private var attempt = 0

    /// `watchdog` returns when a write that is stuck inside one command must be
    /// given up. It is slightly longer than the writer's own limit.
    public init(
        makeReader: @escaping () -> any TagReader,
        makeClock: @escaping () -> WriterClock = { .continuous },
        watchdog: @escaping () async -> Void = { try? await Task.sleep(for: .seconds(18)) }
    ) {
        self.makeReader = makeReader
        self.makeClock = makeClock
        self.watchdog = watchdog
    }

    public var isBusy: Bool {
        switch state {
        case .waitingForTag, .writing, .refreshing: true
        case .idle, .succeeded, .failed: false
        }
    }

    public func start(frame: Data) {
        guard !isBusy else { return }
        self.frame = frame
        writer = nil
        tagKind = nil
        isHandlingTag = false
        attempt += 1
        let current = attempt
        state = .waitingForTag
        let reader = makeReader()
        self.reader = reader
        reader.begin(message: "Hold the top of your iPhone against the back of the tag and keep it still.") {
            [weak self] event in
            guard let self, self.attempt == current else { return }
            self.handle(event)
        }
    }

    /// Sends the same label again from the beginning.
    public func retry() {
        guard let frame else { return }
        start(frame: frame)
    }

    /// Clears the result of a finished write.
    public func reset() {
        if !isBusy { state = .idle }
    }

    private func handle(_ event: TagReaderEvent) {
        switch event {
        case .detected(let tags): detected(tags)
        case .ended(let reason): ended(reason)
        }
    }

    private func detected(_ tags: [DetectedTag]) {
        guard !isHandlingTag else { return }
        guard tags.count == 1, let tag = tags.first else {
            reader?.show(message: "More than one tag found. Hold just one to the iPhone.")
            reader?.restartPolling()
            return
        }
        tagKind = tag.kind
        switch tag.kind {
        case .rev22:
            isHandlingTag = true
            let current = attempt
            Task { await write(to: tag, attempt: current) }
        case .originalWaveshare:
            fail("This is an older Waveshare module. Only Rev2.2 modules are supported.")
        case .unknown:
            fail("This isn't a supported Waveshare module.")
        }
    }

    private func write(to tag: DetectedTag, attempt current: Int) async {
        guard let frame else { return }
        let watchdogTask = Task { [watchdog] in
            await watchdog()
            guard !Task.isCancelled, self.attempt == current else { return }
            let step = self.writer?.step ?? .connect
            self.fail(WriteError(
                kind: step == .waitForRefresh ? .refreshNotConfirmed : .timedOut,
                step: step, lastReply: self.writer?.lastReply
            ))
        }
        defer { watchdogTask.cancel() }

        let transport: any TagTransport
        do {
            transport = try await tag.connect()
        } catch {
            guard attempt == current else { return }
            fail(WriteError(
                kind: .lostContact, step: .connect, lastReply: nil, reason: error.localizedDescription
            ))
            return
        }
        guard attempt == current else { return }

        let clock = makeClock()
        let start = clock.now()
        let writer = Rev22Writer(transport: transport, clock: clock)
        self.writer = writer
        do {
            try await writer.write(frame) { progress in
                guard self.attempt == current else { return }
                self.show(progress)
            }
            guard attempt == current else { return }
            lastWriteDuration = clock.now() - start
            state = .succeeded
            attempt += 1
            reader?.finish(message: "Done. The label is on the tag.")
            reader = nil
        } catch let error as WriteError {
            guard attempt == current else { return }
            fail(error)
        } catch {
            guard attempt == current else { return }
            fail(WriteError(
                kind: .lostContact, step: writer.step, lastReply: writer.lastReply,
                reason: error.localizedDescription
            ))
        }
    }

    private func show(_ progress: WriteProgress) {
        switch progress {
        case .sending(let percent):
            state = .writing(percent: percent)
            reader?.show(message: "Sending label… \(percent)%")
        case .refreshing:
            state = .refreshing
            reader?.show(message: "Almost done. Keep holding the iPhone in place while the screen refreshes.")
        }
    }

    private func ended(_ reason: TagReaderEvent.EndReason) {
        if isHandlingTag {
            let text = switch reason {
            case .cancelled: "Cancelled by the user"
            case .timedOut: "The NFC session timed out"
            case .other(let description): description
            }
            let error = WriteError(
                kind: .lostContact, step: writer?.step ?? .connect, lastReply: writer?.lastReply, reason: text
            )
            fail(error, message: reason == .cancelled
                ? "The write was cancelled before it finished. The tag may show an incomplete label."
                : nil)
            return
        }
        switch reason {
        case .cancelled:
            attempt += 1
            reader = nil
            state = .idle
        case .timedOut:
            fail("No tag was found. Hold the top of the iPhone against the back of the tag and try again.")
        case .other(let description):
            fail("The NFC session couldn't be used. Try again.", reason: description)
        }
    }

    private func fail(_ error: WriteError, message: String? = nil) {
        let explanation = switch error.kind {
        case .lostContact:
            "Contact with the tag was lost. Move or turn the iPhone slightly, keep it still and try again."
        case .unexpectedReply:
            error.step == .unlock
                ? "The tag refused to unlock. Its password may have been changed."
                : "The tag gave an unexpected answer. Try again."
        case .refreshNotConfirmed:
            "The label was sent, but the tag didn't confirm that its screen refreshed. Check it or try again."
        case .timedOut:
            "The write took too long. Move the iPhone slightly and try again."
        }
        fail(message ?? explanation, step: error.step, lastReply: error.lastReply, reason: error.reason)
    }

    private func fail(_ message: String, step: WriteStep? = nil, lastReply: Data? = nil, reason: String? = nil) {
        var lines = ["Tag: \(tagKind?.name ?? "none detected")"]
        lines.append("Step: \(step?.rawValue ?? "detect")")
        let reply = lastReply?.map { String(format: "%02X", $0) }.joined(separator: " ")
        lines.append("Last reply: \(reply ?? "none")")
        if let reason { lines.append("Reason: \(reason)") }
        state = .failed(WriteFailure(message: message, details: lines.joined(separator: "\n")))
        attempt += 1
        reader?.fail(message: message)
        reader = nil
    }
}
