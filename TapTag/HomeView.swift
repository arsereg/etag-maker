import SwiftUI
import TapTagKit

/// All stored labels, stacked like cards in a wallet with the latest in front.
struct HomeView: View {
    let model: LabelModel
    @State private var isAskingAboutDraft = false

    private static let slabHeight: CGFloat = 176
    private static let overlap: CGFloat = 48

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("On tap").font(Theme.display(42)).accessibilityAddTraits(.isHeader)
                Spacer()
                if !model.labels.isEmpty {
                    Button(action: startLabel) {
                        Image(systemName: "plus")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(Theme.background)
                            .frame(width: 54, height: 54)
                            .background(Theme.foam, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("New label")
                    .accessibilityIdentifier("New label")
                }
            }
            .frame(minHeight: 54)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            if model.labels.isEmpty { empty } else { stack }
        }
        .alert("You have an unfinished label", isPresented: $isAskingAboutDraft) {
            Button("Continue it") { model.continueDraft() }
            Button("Start over", role: .destructive) { model.startNewLabel() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Starting over discards it.")
        }
    }

    private func startLabel() {
        if model.hasDraft { isAskingAboutDraft = true } else { model.startNewLabel() }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 10) {
            Spacer().frame(height: 60)
            Text("No labels yet").font(Theme.display(30, relativeTo: .title))
            Text("Create one, and it stays here so you can write it again.")
                .font(Theme.text(.body))
                .opacity(0.8)
            Spacer()
            Button("New label", action: startLabel)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("New label")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.bottom, 10)
    }

    private var stack: some View {
        GeometryReader { proxy in
            let labels = Array(model.labels.reversed())
            let behind = CGFloat(labels.count - 1) * (Self.slabHeight - Self.overlap)
            let bottomInset = proxy.safeAreaInsets.bottom
            ScrollView {
                VStack(spacing: -Self.overlap) {
                    ForEach(Array(labels.enumerated()), id: \.element.id) { index, label in
                        if label.id == model.labels.first?.id {
                            front(label, height: max(330, proxy.size.height - 24 - behind), bottomInset: bottomInset)
                        } else {
                            Button { model.open(label) } label: {
                                summary(label)
                                    .frame(height: Self.slabHeight, alignment: .top)
                                    .contentShape(Rectangle())
                            }
                                .buttonStyle(SlabButtonStyle())
                                .background { Slab(depth: labels.count - 1 - index) }
                                .stored(label)
                        }
                    }
                }
                // Room for the top slab's edge to move.
                .padding(.top, 24)
            }
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(.bottom)
        }
    }

    private func summary(_ label: StoredLabel) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text(label.details.trimmedName)
                .font(Theme.display(34))
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                ForEach(label.details.strengthParts, id: \.self) { Text($0) }
            }
            .font(Theme.text(.headline))
            .fixedSize()
        }
        .foregroundStyle(Theme.ink)
        // Two lines of the name fit above the next slab.
        .frame(maxHeight: Self.slabHeight - Self.overlap - 44, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 26)
        .padding(.top, 28)
        .frame(maxWidth: .infinity, alignment: .top)
    }

    /// The latest label, with room to show it and write it straight away.
    private func front(_ label: StoredLabel, height: CGFloat, bottomInset: CGFloat) -> some View {
        VStack(spacing: 0) {
            Button { model.open(label) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    summary(label)
                    Text(label.writtenText)
                        .font(Theme.text(.subheadline))
                        .foregroundStyle(Theme.ink.opacity(0.8))
                        .padding(.horizontal, 26)
                        .padding(.top, 10)
                    ViewThatFits(in: .vertical) {
                        ForEach([1.34, 1, 0.67], id: \.self) { scale in thumbnail(label, scale: scale) }
                        Color.clear
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(SlabButtonStyle())
            .stored(label)
            Button("Write to tag") {
                model.open(label)
                model.write(label)
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.horizontal, 20)
            .padding(.bottom, 10)
        }
        .frame(height: height)
        .background {
            // Reaches past the end, so there is no gap when scrolling beyond it.
            Slab(depth: 0).padding(.bottom, -bottomInset - 500)
        }
    }

    @ViewBuilder private func thumbnail(_ label: StoredLabel, scale: CGFloat) -> some View {
        if let bitmap = model.bitmaps[label.id] {
            FramedLabel(bitmap: bitmap, scale: scale).padding(.vertical, 20).accessibilityHidden(true)
        }
    }
}

private extension View {
    func stored(_ label: StoredLabel) -> some View {
        accessibilityLabel(
                ([label.details.trimmedName] + label.details.strengthParts + [label.writtenText]).joined(separator: ", ")
            )
            .accessibilityIdentifier("Stored label")
    }
}

private struct SlabButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}
