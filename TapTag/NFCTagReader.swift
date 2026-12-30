@preconcurrency import CoreNFC
import Foundation
import TapTagKit

/// The system NFC prompt, for one write.
final class NFCTagReader: NSObject, TagReader {
    private var session: NFCTagReaderSession?
    private var onEvent: ((TagReaderEvent) -> Void)?

    func begin(message: String, onEvent: @escaping @MainActor (TagReaderEvent) -> Void) {
        self.onEvent = onEvent
        guard let session = NFCTagReaderSession(pollingOption: .iso14443, delegate: self, queue: .main) else {
            onEvent(.ended(.other("The NFC session couldn't be created")))
            return
        }
        self.session = session
        session.alertMessage = message
        session.begin()
    }

    func show(message: String) { session?.alertMessage = message }

    func restartPolling() { session?.restartPolling() }

    func finish(message: String) {
        session?.alertMessage = message
        session?.invalidate()
    }

    func fail(message: String) { session?.invalidate(errorMessage: message) }

    private func describe(_ tag: NFCTag, in session: NFCTagReaderSession) -> DetectedTag {
        switch tag {
        case .iso7816(let card):
            DetectedTag(kind: .iso7816(historicalBytes: card.historicalBytes)) {
                try await session.connect(to: tag)
                return ISO7816Transport(tag: card)
            }
        case .miFare(let card):
            DetectedTag(kind: .miFare(identifier: card.identifier)) { throw UnsupportedTag() }
        default:
            DetectedTag(kind: .unknown) { throw UnsupportedTag() }
        }
    }
}

private struct UnsupportedTag: Error {}

// The session was created with the main queue, so callbacks arrive there.
extension NFCTagReader: NFCTagReaderSessionDelegate {
    nonisolated func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        MainActor.assumeIsolated { onEvent?(.detected(tags.map { describe($0, in: session) })) }
    }

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: any Error) {
        let reason: TagReaderEvent.EndReason = switch (error as? NFCReaderError)?.code {
        case .readerSessionInvalidationErrorUserCanceled: .cancelled
        case .readerSessionInvalidationErrorSessionTimeout: .timedOut
        default: .other(error.localizedDescription)
        }
        MainActor.assumeIsolated {
            self.session = nil
            onEvent?(.ended(reason))
        }
    }
}

struct InvalidAPDU: LocalizedError {
    var errorDescription: String? { "The command isn't a valid APDU" }
}

struct ISO7816Transport: TagTransport {
    let tag: any NFCISO7816Tag

    static func apdu(_ command: Data) throws -> NFCISO7816APDU {
        guard let apdu = NFCISO7816APDU(data: command) else { throw InvalidAPDU() }
        return apdu
    }

    func send(_ command: Data) async throws -> Data {
        let apdu = try Self.apdu(command)
        return try await withCheckedThrowingContinuation { continuation in
            tag.sendCommand(apdu: apdu) { data, sw1, sw2, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: data + [sw1, sw2])
                }
            }
        }
    }
}
