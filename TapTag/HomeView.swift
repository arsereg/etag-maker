import SwiftUI
import TapTagKit

/// All stored labels, stacked like cards in a wallet with the latest in front.
/// The one in the center opens up to show its preview.
struct HomeView: View {
    let model: LabelModel
    @State private var isAskingAboutDraft = false
    @State private var isSearching = false
    @State private var query = ""
    @FocusState private var isTyping: Bool
    /// The label to scroll to.
    @State private var target: UUID?
    /// The label in the center now.
    @State private var centered: UUID?
    @State private var labelBeforeSearch: UUID?
    /// The label the stack opens at, also after a search.
    @State private var start: UUID?
    @State private var givesFeedback = false

    private static let titleHeight: CGFloat = 78
    fileprivate nonisolated static let space = "stack"

    init(model: LabelModel) {
        self.model = model
        _start = State(initialValue: model.homeLabel ?? model.labels.first?.id)
    }

    var body: some View {
        Group {
            if model.labels.isEmpty {
                empty
            } else {
                ZStack(alignment: .bottom) {
                    // The labels stay where they are when the keyboard opens. The search field moves up with it.
                    stack.ignoresSafeArea(.keyboard)
                    bar
                }
            }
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

    private var title: some View {
        Text("On tap")
            .font(Theme.display(42))
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, minHeight: Self.titleHeight, alignment: .leading)
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 10) {
            title
            Spacer().frame(height: 50)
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

    // MARK: Search and new label

    /// Stays in place while the labels scroll behind it.
    private var bar: some View {
        HStack(spacing: 12) {
            if isSearching {
                searchField
                circleButton("Close search", systemImage: "xmark", action: endSearch)
            } else {
                // Both on the right, where they don't cover names.
                Spacer()
                circleButton("Search", systemImage: "magnifyingglass", action: startSearch)
                circleButton("New label", systemImage: "plus", action: startLabel)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 10)
    }

    private func circleButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.background)
                .frame(width: 54, height: 54)
                .background(Theme.foam, in: Circle())
                .shadow(color: .black.opacity(0.35), radius: 10, y: 3)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(title)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.body.weight(.semibold)).accessibilityHidden(true)
            TextField("Search beers", text: $query, prompt: Text("Name, brewery or style").foregroundStyle(Theme.background.opacity(0.5)))
                .font(Theme.text(.headline))
                .tint(Theme.background)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($isTyping)
                .accessibilityIdentifier("Search beers")
        }
        .foregroundStyle(Theme.background)
        .padding(.horizontal, 20)
        .frame(height: 54)
        .background(Theme.foam, in: Capsule())
        .shadow(color: .black.opacity(0.35), radius: 10, y: 3)
        .contentShape(Capsule())
        .onTapGesture { isTyping = true }
        .onAppear { isTyping = true }
    }

    private func startSearch() {
        labelBeforeSearch = centered
        withAnimation(.snappy(duration: 0.3)) {
            isSearching = true
            target = shown.first?.id
        }
    }

    private func endSearch() {
        let label = query.isEmpty ? labelBeforeSearch : centered ?? labelBeforeSearch
        isTyping = false
        withAnimation(.snappy(duration: 0.3)) {
            isSearching = false
            query = ""
            start = label
            target = label
        }
    }

    // MARK: Labels

    /// The latest is last, in front of the others. Search results start with the latest instead.
    private var shown: [StoredLabel] {
        isSearching ? model.labels.matching(query) : model.labels.reversed()
    }

    private var stack: some View {
        GeometryReader { proxy in
            let labels = shown
            // Every label's place, so that it stays the same while results come and go.
            let places = Dictionary(uniqueKeysWithValues: model.labels.enumerated().map { ($1.id, Double($0)) })
            let layout = SlabLayout(
                height: proxy.size.height, firstTop: isSearching ? 24 : Self.titleHeight + 24, isOpen: !isTyping, count: labels.count
            )
            let slabSize = CGSize(width: proxy.size.width, height: layout.height + proxy.safeAreaInsets.bottom + 250)
            // Only the slabs near the screen exist; the others are empty space.
            let near = labels.firstIndex { $0.id == centered } ?? labels.firstIndex { $0.id == start } ?? 0
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(labels.enumerated()), id: \.element.id) { index, label in
                        ZStack(alignment: .top) {
                            if (near - 4...near + 8).contains(index) {
                                SlabRow(
                                    label: label, bitmap: model.bitmaps[label.id], index: index, layout: layout,
                                    slabSize: slabSize, isOpen: layout.isOpen && label.id == centered
                                ) { model.open(label) }
                                .equatable()
                            }
                        }
                        // The slabs in front cover the rest of it.
                        .frame(maxWidth: .infinity, minHeight: SlabLayout.pitch, maxHeight: SlabLayout.pitch, alignment: .top)
                        .zIndex((places[label.id] ?? 0) * (isSearching ? 1 : -1))
                    }
                }
                .scrollTargetLayout()
                // Searching reverses the order, and the slabs must be stacked anew.
                .id(isSearching)
                .background(alignment: .top) {
                    GeometryReader { content in
                        let index = layout.centeredIndex(contentTop: content.frame(in: .named(Self.space)).minY)
                        let id = labels.isEmpty ? nil : labels[min(max(index, 0), labels.count - 1)].id
                        Color.clear.onChange(of: id, initial: true) { centered = id }
                    }
                }
                .overlay(alignment: .top) {
                    title
                        .padding(.horizontal, 24)
                        .frame(height: 0, alignment: .bottom)
                        .opacity(isSearching ? 0 : 1)
                        .accessibilityHidden(isSearching)
                        .visualEffect { content, proxy in
                            content.offset(y: layout.titleOffset(contentTop: proxy.frame(in: .named(Self.space)).minY))
                        }
                }
            }
            .safeAreaPadding(.top, layout.top)
            .safeAreaPadding(.bottom, layout.bottom)
            .scrollPosition(id: $target, anchor: .top)
            // The position isn't applied to the first layout. As every label takes the same distance,
            // the one to open at is this far down.
            .defaultScrollAnchor(isSearching ? .top : UnitPoint(
                x: 0.5, y: CGFloat(labels.firstIndex { $0.id == start } ?? 0) / CGFloat(max(labels.count - 1, 1))
            ))
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .coordinateSpace(.named(Self.space))
            .animation(.snappy(duration: 0.35), value: isTyping)
            .overlay(alignment: .top) {
                // Labels reach the top of the screen. This keeps the time and battery readable over them.
                LinearGradient(
                    colors: [Theme.background.opacity(0.7), Theme.background.opacity(0)], startPoint: .top, endPoint: .bottom
                )
                .frame(height: proxy.safeAreaInsets.top + 16)
                .offset(y: -proxy.safeAreaInsets.top)
                .allowsHitTesting(false)
            }
            .overlay(alignment: .top) {
                if labels.isEmpty {
                    Text("No beer matches \u{201C}\(query)\u{201D}")
                        .font(Theme.display(30, relativeTo: .title))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(24)
                }
            }
            .onChange(of: query) {
                if isSearching { target = shown.first?.id }
            }
            .sensoryFeedback(.selection, trigger: centered) { _, _ in givesFeedback && !isTyping }
        }
        // Moving to the first label on opening isn't a scroll step.
        .task {
            try? await Task.sleep(for: .milliseconds(500))
            givesFeedback = true
        }
    }
}

/// One label in the stack. It is only updated when something in it changes, not while scrolling.
private struct SlabRow: View, Equatable {
    let label: StoredLabel
    let bitmap: Bitmap?
    let index: Int
    let layout: SlabLayout
    let slabSize: CGSize
    let isOpen: Bool
    let open: () -> Void
    @Environment(\.displayScale) private var displayScale

    static func == (a: SlabRow, b: SlabRow) -> Bool {
        a.label.id == b.label.id && a.label.usedAt == b.label.usedAt && a.bitmap == b.bitmap && a.index == b.index
            && a.layout == b.layout && a.slabSize == b.slabSize && a.isOpen == b.isOpen
    }

    var body: some View {
        // Each part moves by itself, since a view inside a moved one would measure the wrong position.
        ZStack(alignment: .top) {
            Slab(size: slabSize)
                .visualEffect { [index, layout] content, proxy in
                    content.offset(y: layout.offset(index: index, top: proxy.frame(in: .named(HomeView.space)).minY))
                }
            Slab(size: slabSize, isDark: true)
                .visualEffect { [index, layout] content, proxy in
                    let top = proxy.frame(in: .named(HomeView.space)).minY
                    return content.opacity(layout.darkness(index: index, top: top)).offset(y: layout.offset(index: index, top: top))
                }
            Button(action: open) {
                summary
                    // Only the part in view reacts to taps.
                    .frame(height: isOpen ? layout.openHeight : SlabLayout.gap, alignment: .top)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SlabButtonStyle())
            .stored(label)
            .visualEffect { [index, layout] content, proxy in
                content.offset(y: layout.offset(index: index, top: proxy.frame(in: .named(HomeView.space)).minY))
            }
            preview
                .frame(height: layout.openHeight)
                .visualEffect { [index, layout] content, proxy in
                    let top = proxy.frame(in: .named(HomeView.space)).minY
                    return content.opacity(layout.openness(index: index, top: top)).offset(y: layout.offset(index: index, top: top))
                }
                .allowsHitTesting(false)
        }
    }

    private var summary: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label.details.trimmedName)
                    .font(Theme.display(34))
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                    .multilineTextAlignment(.leading)
                if !label.details.originParts.isEmpty {
                    Text(label.details.originParts.joined(separator: ", "))
                        .font(Theme.text(.subheadline))
                        .lineLimit(1)
                        .layoutPriority(1)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                ForEach(label.details.strengthParts, id: \.self) { Text($0) }
            }
            .font(Theme.text(.headline))
            .fixedSize()
        }
        .foregroundStyle(Theme.ink)
        // Two lines of the name fit above the next slab.
        .frame(maxHeight: SlabLayout.gap - 44, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 26)
        .padding(.top, 28)
        .frame(maxWidth: .infinity, alignment: .top)
    }

    /// What a label shows when it is in the center, below its name.
    private var preview: some View {
        VStack(alignment: .leading, spacing: 0) {
            summary.hidden()
            Text(label.writtenText)
                .font(Theme.text(.subheadline))
                .foregroundStyle(Theme.ink.opacity(0.8))
                .padding(.horizontal, 26)
                .padding(.top, 8)
            // An overlay, since its shadow is larger than the space for it.
            Color.clear.overlay { thumbnail }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private var thumbnail: some View {
        let scales: [CGFloat] = [1.34, 1, 0.67]
        // The name and date take about 130 points, and the module's frame 40.
        if let bitmap, let scale = scales.first(where: { CGFloat(Panel.height) * $0 + 40 <= layout.openHeight - 145 }) {
            ZStack {
                Image(uiImage: ModuleTexture.picture(scale: scale, displayScale: displayScale))
                // The frame is 12 points wide at the top and 28 at the bottom.
                LabelImage(bitmap: bitmap, scale: scale).offset(y: -8)
            }
        }
    }
}

/// The drawing of the module with its shadow, made once and shared by all labels.
@MainActor
private enum ModuleTexture {
    private static var pictures: [CGFloat: UIImage] = [:]

    static func picture(scale: CGFloat, displayScale: CGFloat) -> UIImage {
        if let picture = pictures[scale] { return picture }
        let blank = Bitmap(width: Panel.width, height: Panel.height)
        let renderer = ImageRenderer(
            // Room for the shadow, equal on all sides so that the module stays in the middle.
            content: FramedLabel(bitmap: blank, scale: scale).padding(80).environment(\.displayScale, displayScale)
        )
        renderer.scale = displayScale
        let picture = renderer.uiImage ?? UIImage()
        pictures[scale] = picture
        return picture
    }
}

/// Where the slabs are while scrolling. Each takes the same scroll distance, and only their drawing
/// moves: as one leaves the center it closes exactly as much as the next opens, so nothing jumps.
private struct SlabLayout: Equatable {
    /// How much of a closed slab is in view.
    static let gap: CGFloat = 128
    /// The scroll distance from one slab to the next. It is longer than the gap, so that the
    /// slab coming into the center doesn't race ahead of the finger.
    static let pitch: CGFloat = 160

    let height: CGFloat
    /// The top of the first slab when it is in the center, below the title.
    let firstTop: CGFloat
    /// Whether the slab in the center opens.
    let isOpen: Bool
    let count: Int
    let openHeight: CGFloat
    /// The top of the slab in the center.
    let top: CGFloat

    init(height: CGFloat, firstTop: CGFloat, isOpen: Bool, count: Int) {
        let bar: CGFloat = 64
        self.height = height
        self.firstTop = firstTop
        self.isOpen = isOpen
        self.count = count
        openHeight = max(Self.gap, min(480, height - bar - 200))
        top = max(0, (height - bar - openHeight) / 2)
    }

    /// Lets the last slab reach the center.
    var bottom: CGFloat { max(0, height - top - Self.pitch) }

    func centeredIndex(contentTop: CGFloat) -> Int { Int(((top - contentTop) / Self.pitch).rounded()) }

    /// How far a slab is from the center, in slabs. Negative is above it.
    private func distance(_ slabTop: CGFloat) -> CGFloat { (slabTop - top) / Self.pitch }

    /// The same, but pulling the stack past its end doesn't count, so the last slab stays open.
    private func distance(index: Int, _ slabTop: CGFloat) -> CGFloat {
        let index = CGFloat(index)
        return index - min(max(index - distance(slabTop), 0), CGFloat(max(count - 1, 0)))
    }

    func offset(index: Int, top slabTop: CGFloat) -> CGFloat {
        let distance = distance(slabTop)
        let part = min(max(self.distance(index: index, slabTop), 0), 1)
        // Starts and ends gently, so a slab doesn't change speed with a jolt.
        let eased = (part + part * part * (3 - 2 * part)) / 2
        let opened = isOpen ? (openHeight - Self.gap) * eased : 0
        return opened - distance * (Self.pitch - Self.gap) + shift(contentTop: slabTop - CGFloat(index) * Self.pitch)
    }

    /// Moves everything so that the first slab sits right below the title.
    func shift(contentTop: CGFloat) -> CGFloat {
        let scrolled = (top - contentTop) / Self.pitch
        return (firstTop - top) * min(max(1 - scrolled / 2, 0), 1)
    }

    /// The title scrolls along with the first slab.
    func titleOffset(contentTop: CGFloat) -> CGFloat {
        (top - contentTop) / Self.pitch * (Self.pitch - Self.gap) + shift(contentTop: contentTop) - 24
    }

    /// From 1 in the center to 0 before the next slab gets there.
    func openness(index: Int, top slabTop: CGFloat) -> CGFloat {
        isOpen ? max(0, 1 - abs(distance(index: index, slabTop)) * 1.5) : 0
    }

    /// Slabs away from the center are a darker gold.
    func darkness(index: Int, top slabTop: CGFloat) -> Double { min(abs(distance(index: index, slabTop)), 3) / 3 }
}

private extension View {
    func stored(_ label: StoredLabel) -> some View {
        accessibilityLabel(
                ([label.details.trimmedName] + label.details.originParts + label.details.strengthParts + [label.writtenText]).joined(separator: ", ")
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
