import Foundation

/// Sends one command to a connected tag and returns its whole reply,
/// status bytes included.
@MainActor
public protocol TagTransport {
    func send(_ command: Data) async throws -> Data
}

public enum WriteStep: String, Sendable {
    case connect, unlock, reset, configure, sendImage, refresh, waitForRefresh
}

public struct WriteError: Error, Equatable, Sendable {
    public enum Kind: Sendable {
        /// Communication with the module broke off.
        case lostContact
        /// The module answered, but not with success.
        case unexpectedReply
        /// The image was sent, but the module never said the refresh finished.
        case refreshNotConfirmed
        /// The write ran out of time before the refresh started.
        case timedOut
    }

    public let kind: Kind
    public let step: WriteStep
    public let lastReply: Data?
    public let reason: String?

    public init(kind: Kind, step: WriteStep, lastReply: Data?, reason: String? = nil) {
        self.kind = kind
        self.step = step
        self.lastReply = lastReply
        self.reason = reason
    }
}

public enum WriteProgress: Equatable, Sendable {
    case sending(percent: Int)
    case refreshing
}
