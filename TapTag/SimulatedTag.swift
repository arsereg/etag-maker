#if DEBUG
import Foundation
import TapTagKit

/// Stands in for the NFC prompt and tag, for UI tests and the Simulator.
/// Launch with `-simulateTag success` (or another scenario).
final class SimulatedTagReader: TagReader, TagTransport {
    enum Scenario: String {
        case success, lostContact, unsupported, unconfirmed, cancelled
    }

    private let scenario: Scenario
    private var sent = 0
    private var polls = 0

    init(scenario: Scenario) { self.scenario = scenario }

    func begin(message: String, onEvent: @escaping @MainActor (TagReaderEvent) -> Void) {
        Task {
            try? await Task.sleep(for: .seconds(scenario == .cancelled ? 4 : 1))
            switch scenario {
            case .cancelled: onEvent(.ended(.cancelled))
            case .unsupported: onEvent(.detected([DetectedTag(kind: .unknown) { self }]))
            default: onEvent(.detected([DetectedTag(kind: .rev22) { self }]))
            }
        }
    }

    func show(message: String) {}
    func restartPolling() {}
    func finish(message: String) {}
    func fail(message: String) {}

    func send(_ command: Data) async throws -> Data {
        try await Task.sleep(for: .milliseconds(30))
        sent += 1
        if scenario == .lostContact, sent == 35 { throw CocoaError(.userCancelled) }
        let isPoll = command[command.startIndex + 1] == 0x9B
        guard isPoll else { return Data([0x90, 0x00]) }
        polls += 1
        // Busy for about 2 s.
        return Data([scenario == .unconfirmed || polls < 10 ? 1 : 0, 0x90, 0x00])
    }
}

extension LabelModel {
    /// A model with a simulated tag, when launched with test arguments.
    static func simulated() -> LabelModel? {
        let arguments = UserDefaults.standard
        if arguments.bool(forKey: "resetData") {
            let drafts = DraftStore(), store = LabelStore()
            try? drafts.clear()
            drafts.save(isFlipped: false)
            for label in store.load() { try? store.delete(label.id) }
        }
        guard let scenario = arguments.string(forKey: "simulateTag").flatMap(SimulatedTagReader.Scenario.init)
        else { return nil }
        return LabelModel(
            store: LabelStore(),
            drafts: DraftStore(),
            writer: WriteController(makeReader: { SimulatedTagReader(scenario: scenario) }),
            isNFCAvailable: true
        )
    }
}
#endif
