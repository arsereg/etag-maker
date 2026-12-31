import CoreGraphics
import CoreNFC
import Foundation
import Observation
import TapTagKit

enum WizardStep: Int, CaseIterable {
    case name, strength, logo
}

enum Screen: Equatable {
    case home
    case wizard(WizardStep)
    /// A stored label. The wizard ends here too, once it has stored the label.
    case label(UUID, fromWizard: Bool)
}

@MainActor
@Observable
final class LabelModel {
    private(set) var screen = Screen.home
    private(set) var isMovingForward = true

    /// Stored labels, most recently used first.
    private(set) var labels: [StoredLabel]
    /// Stored labels as they will be seen on the mounted tag.
    private(set) var bitmaps: [UUID: Bitmap]
    private(set) var storageError: String?
    /// The label the home screen starts at: the last one opened, or nil for the latest.
    private(set) var homeLabel: UUID?

    // The label in the wizard.
    var details = BeerDetails() {
        didSet { if details != oldValue { wizardChanged { drafts.save(details: details) } } }
    }
    var logoStyle = LogoStyle.lineArt {
        didSet { if logoStyle != oldValue { wizardChanged { drafts.save(logoStyle: logoStyle) } } }
    }
    private(set) var logo: CGImage?
    private(set) var logoError: String?
    private(set) var wizardBitmap: Bitmap
    /// The stored label being edited, or nil for a new one.
    private(set) var original: StoredLabel?
    private(set) var hasUnsavedEdits = false
    private(set) var hasDraft: Bool

    var isFlipped: Bool {
        didSet {
            guard isFlipped != oldValue else { return }
            drafts.save(isFlipped: isFlipped)
            writer.reset()
        }
    }

    let writer: WriteController
    let isNFCAvailable: Bool
    private let store: LabelStore
    private let drafts: DraftStore
    private var isLoading = false
    private var writingID: UUID?

    init(store: LabelStore, drafts: DraftStore, writer: WriteController, isNFCAvailable: Bool) {
        self.store = store
        self.drafts = drafts
        self.writer = writer
        self.isNFCAvailable = isNFCAvailable
        let stored = store.load()
        labels = stored
        bitmaps = Dictionary(uniqueKeysWithValues: stored.map { ($0.id, $0.render()) })
        let draft = drafts.load()
        isFlipped = draft.isFlipped
        hasDraft = !draft.isEmpty
        wizardBitmap = Self.render(BeerDetails(), nil, .lineArt)
    }

    static func launch() -> LabelModel {
        #if DEBUG
        if let model = simulated() { return model }
        #endif
        return LabelModel(
            store: LabelStore(),
            drafts: DraftStore(),
            writer: WriteController(makeReader: { NFCTagReader() }),
            isNFCAvailable: NFCTagReaderSession.readingAvailable
        )
    }

    // MARK: Wizard

    func startNewLabel() {
        try? drafts.clear()
        hasDraft = false
        load(LabelDraft(), original: nil)
        go(to: .wizard(.name))
    }

    func continueDraft() {
        let draft = drafts.load()
        load(draft, original: nil)
        go(to: .wizard(WizardStep(rawValue: draft.step) ?? .name))
    }

    func edit(_ label: StoredLabel) {
        guard !writer.isBusy else { return }
        var draft = LabelDraft()
        draft.details = label.details
        draft.logo = label.logo
        draft.logoStyle = label.logoStyle
        load(draft, original: label)
        go(to: .wizard(.name))
    }

    var canContinue: Bool {
        switch screen {
        case .wizard(.name): details.isNameStepValid
        case .wizard(.strength): details.ibuError == nil && details.abvError == nil
        case .wizard(.logo): details.isValid
        default: false
        }
    }

    func nextStep() {
        guard canContinue, case .wizard(let step) = screen else { return }
        if let next = WizardStep(rawValue: step.rawValue + 1) {
            show(next, forward: true)
        } else {
            storeLabel()
        }
    }

    func previousStep() {
        guard case .wizard(let step) = screen, let previous = WizardStep(rawValue: step.rawValue - 1) else { return }
        show(previous, forward: false)
    }

    /// Leaves the wizard. A new label is kept as a draft; edits to a stored one are dropped.
    func closeWizard() {
        if let original {
            go(to: .label(original.id, fromWizard: false), forward: false)
        } else {
            hasDraft = !drafts.load().isEmpty
            go(to: .home, forward: false)
        }
    }

    /// Uses the image, or keeps the current logo if the data isn't one.
    func setLogo(from data: Data?) {
        guard let data, let image = Logo.decode(data) else {
            logoError = "That file couldn't be read as an image."
            return
        }
        replaceLogo(with: image)
    }

    func removeLogo() { replaceLogo(with: nil) }

    private func replaceLogo(with image: CGImage?) {
        logo = image
        logoError = nil
        wizardChanged {
            do {
                try drafts.save(logo: image)
            } catch {
                logoError = "The logo couldn't be saved, so it will be lost if you close the app now."
            }
        }
    }

    private func show(_ step: WizardStep, forward: Bool) {
        if original == nil { drafts.save(step: step.rawValue) }
        go(to: .wizard(step), forward: forward)
    }

    private func load(_ draft: LabelDraft, original: StoredLabel?) {
        isLoading = true
        defer { isLoading = false }
        self.original = original
        details = draft.details
        logo = draft.logo
        logoStyle = draft.logoStyle
        logoError = nil
        storageError = nil
        hasUnsavedEdits = false
        wizardBitmap = renderWizard()
    }

    private func wizardChanged(saveDraft: () -> Void) {
        guard !isLoading else { return }
        if original == nil { saveDraft() } else { hasUnsavedEdits = true }
        wizardBitmap = renderWizard()
    }

    private func renderWizard() -> Bitmap {
        let bitmap = Self.render(details, logo, logoStyle)
        return original?.isNegative == true ? bitmap.inverted() : bitmap
    }

    private func storeLabel() {
        var label = original ?? StoredLabel(details: details, logo: logo, logoStyle: logoStyle)
        label.details = details
        label.logo = logo
        label.logoStyle = logoStyle
        label.usedAt = .now
        guard save(label) else { return }
        if original == nil {
            try? drafts.clear()
            hasDraft = false
        }
        writer.reset()
        homeLabel = label.id
        go(to: .label(label.id, fromWizard: true))
    }

    // MARK: Stored labels

    func label(_ id: UUID) -> StoredLabel? { labels.first { $0.id == id } }

    func open(_ label: StoredLabel) {
        writer.reset()
        storageError = nil
        homeLabel = label.id
        go(to: .label(label.id, fromWizard: false))
    }

    func goHome() {
        guard !writer.isBusy else { return }
        writer.reset()
        go(to: .home, forward: false)
    }

    /// Stores the label as white on black, or back. It keeps its place among the others.
    func setNegative(_ isNegative: Bool, for label: StoredLabel) {
        guard !writer.isBusy, let index = labels.firstIndex(where: { $0.id == label.id }) else { return }
        var label = labels[index]
        label.isNegative = isNegative
        do {
            try store.save(label)
        } catch {
            storageError = "The label couldn't be stored. Check that the iPhone has free space."
            return
        }
        storageError = nil
        writer.reset()
        labels[index] = label
        bitmaps[label.id] = label.render()
    }

    func delete(_ label: StoredLabel) {
        guard !writer.isBusy else { return }
        do {
            try store.delete(label.id)
        } catch {
            storageError = "The label couldn't be deleted."
            return
        }
        homeLabel = nil
        goHome()
        labels.removeAll { $0.id == label.id }
        bitmaps[label.id] = nil
    }

    @discardableResult private func save(_ label: StoredLabel) -> Bool {
        do {
            try store.save(label)
        } catch {
            storageError = "The label couldn't be stored. Check that the iPhone has free space."
            return false
        }
        storageError = nil
        labels.removeAll { $0.id == label.id }
        labels.insert(label, at: 0)
        bitmaps[label.id] = label.render()
        return true
    }

    // MARK: Writing

    var canWrite: Bool { isNFCAvailable && !writer.isBusy }

    func write(_ label: StoredLabel) {
        guard canWrite, let bitmap = bitmaps[label.id] else { return }
        writingID = label.id
        writer.start(frame: FramePacker.pack(bitmap, flipped: isFlipped))
    }

    /// Records the date of a successful write.
    func writeSucceeded() {
        guard let writingID, var label = label(writingID) else { return }
        label.usedAt = .now
        label.writtenAt = label.usedAt
        save(label)
    }

    private func go(to screen: Screen, forward: Bool = true) {
        isMovingForward = forward
        self.screen = screen
    }

    private static func render(_ details: BeerDetails, _ logo: CGImage?, _ style: LogoStyle) -> Bitmap {
        LabelRenderer.render(LabelContent(details: details, logo: logo, logoStyle: style))
    }
}
