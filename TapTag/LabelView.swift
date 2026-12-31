import SwiftUI
import TapTagKit

/// A stored label: write it, edit it or delete it.
struct LabelView: View {
    @Bindable var model: LabelModel
    let label: StoredLabel
    let fromWizard: Bool
    @State private var isConfirmingDelete = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                IconButton(title: "All labels", systemImage: "chevron.left") { model.goHome() }
                Spacer()
                IconButton(title: "Edit", systemImage: "pencil") { model.edit(label) }
                IconButton(title: "Delete", systemImage: "trash") { isConfirmingDelete = true }
            }
            .disabled(model.writer.isBusy)
            .bar()
            ScrollView {
                VStack(spacing: 26) {
                    ScreenTitle(
                        title: fromWizard ? "Label saved" : label.details.trimmedName,
                        subtitle: fromWizard ? "Write it to a tag now, or any time later." : label.writtenText
                    )
                    if let bitmap = model.bitmaps[label.id] { FramedLabel(bitmap: bitmap, scale: 1.34) }
                    VStack(spacing: 18) {
                        option(
                            "Negative", detail: "White on black.",
                            isOn: Binding { label.isNegative } set: { model.setNegative($0, for: label) }
                        )
                        .accessibilityIdentifier("Negative")
                        option(
                            model.isFlipped ? "Flipped 180°" : "Flip 180°",
                            detail: "Turn on if the label comes out upside down.", isOn: $model.isFlipped
                        )
                        .accessibilityIdentifier("Flip")
                    }
                    .disabled(model.writer.isBusy)
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .fadingTop()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WritePanel(model: model, label: label, showsDone: fromWizard)
        }
        .alert("Delete this label?", isPresented: $isConfirmingDelete) {
            Button("Delete label", role: .destructive) { model.delete(label) }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("This can't be undone. Tags you've already written won't change.")
        }
    }

    private func option(_ title: String, detail: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.text(.headline))
                Text(detail).font(Theme.text(.subheadline))
            }
            .inked()
        }
        .tint(Theme.ink)
    }
}

extension StoredLabel {
    var writtenText: String {
        guard let writtenAt else { return "Not written yet" }
        return "Written \(writtenAt.formatted(date: .abbreviated, time: .shortened))"
    }
}

private struct WritePanel: View {
    let model: LabelModel
    let label: StoredLabel
    let showsDone: Bool

    var body: some View {
        VStack(spacing: 12) {
            if let error = model.storageError {
                Text(error).font(Theme.text(.subheadline)).foregroundStyle(Theme.destructive).statusCard()
            }
            if hasStatus { status.statusCard() }
            HStack(spacing: 12) {
                if showsDone {
                    Button("Done") { model.goHome() }
                        .buttonStyle(GlassButtonStyle(minHeight: 62))
                        .disabled(model.writer.isBusy)
                        .opacity(model.writer.isBusy ? 0.4 : 1)
                }
                Button(isRetry ? "Try again" : "Write to tag") {
                    if isRetry { model.writer.retry() } else { model.write(label) }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(isRetry ? false : !model.canWrite)
            }
        }
        .bar()
    }

    private var hasStatus: Bool { model.writer.state != .idle || !model.isNFCAvailable }

    private var isRetry: Bool {
        if case .failed = model.writer.state { true } else { false }
    }

    @ViewBuilder private var status: some View {
        switch model.writer.state {
        case .idle:
            if !model.isNFCAvailable {
                note("This device can't write NFC tags. You can still create labels.")
            }
        case .waitingForTag:
            note("Hold the iPhone against the tag…")
        case .writing(let percent):
            // The beer rising behind this is the progress bar.
            note("Sending label… \(percent)%").monospacedDigit().contentTransition(.numericText())
        case .refreshing:
            HStack(spacing: 12) {
                ProgressView()
                note("Refreshing the screen. Keep holding…")
            }
        case .succeeded:
            Label {
                Text(successText)
            } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.foam)
            }
                .font(Theme.text(.headline))
                .frame(maxWidth: .infinity, alignment: .leading)
        case .failed(let failure):
            FailureView(failure: failure)
        }
    }

    private var successText: String {
        #if DEBUG
        if let duration = model.writer.lastWriteDuration {
            return "Label written in \(duration.formatted(.units(allowed: [.seconds], fractionalPart: .show(length: 1))))"
        }
        #endif
        return "Label written"
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Theme.text(.headline))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct FailureView: View {
    let failure: WriteFailure
    @State private var showsDetails = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(failure.message, systemImage: "exclamationmark.triangle")
                .font(Theme.text(.subheadline))
                .foregroundStyle(Theme.destructive)
            Button(showsDetails ? "Hide details" : "Show details") { showsDetails.toggle() }
                .font(Theme.text(.footnote))
                .underline()
                .frame(minHeight: 32)
            if showsDetails {
                HStack(alignment: .top) {
                    Text(failure.details)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .accessibilityIdentifier("Failure details")
                    Spacer()
                    Button("Copy") { UIPasteboard.general.string = failure.details }
                        .font(Theme.text(.footnote))
                }
                .padding(12)
                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
