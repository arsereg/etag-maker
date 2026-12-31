import SwiftUI
import TapTagKit

struct ContentView: View {
    let model: LabelModel
    @State private var beer = Beer()
    @State private var burstStart: Date?
    @State private var hasDrained = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            switch model.screen {
            case .home:
                HomeView(model: model).transition(transition)
            case .wizard(let step):
                WizardView(model: model, step: step).id(step).transition(transition)
            case .label(let id, let fromWizard):
                if let label = model.label(id) {
                    LabelView(model: model, label: label, fromWizard: fromWizard).transition(transition)
                }
            }
        }
        .animation(.snappy(duration: 0.35), value: model.screen)
        .font(Theme.text())
        .foregroundStyle(Theme.foreground)
        .environment(\.beer, beer)
        .background { BeerBackground(beer: beer, burstStart: burstStart, isPaused: isStackShown && hasDrained) }
        .task(id: isStackShown) {
            hasDrained = false
            guard isStackShown, (try? await Task.sleep(for: .seconds(1))) != nil else { return }
            hasDrained = true
        }
        .onChange(of: fill, initial: true) { beer.fill = fill }
        .onChange(of: model.writer.isBusy) { beer.isEnergetic = model.writer.isBusy }
        .onChange(of: reduceMotion, initial: true) { beer.isCalm = reduceMotion }
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .background { beer.stopMotion() } else { beer.startMotion() }
        }
        .onChange(of: model.writer.state) { _, state in
            guard state == .succeeded else { return }
            burstStart = .now
            model.writeSucceeded()
        }
        .sensoryFeedback(.success, trigger: burstStart)
        .preferredColorScheme(.dark)
    }

    private var isStackShown: Bool { model.screen == .home && !model.labels.isEmpty }

    /// Each step fills the glass further. While writing, the beer is the progress bar.
    private var fill: Beer.Fill {
        switch model.screen {
        case .home: model.labels.isEmpty ? .part(0.4) : .empty
        case .wizard(.name): .below(172)
        case .wizard(.strength): .below(160)
        // From here on, the heading is in the beer too.
        case .wizard(.logo): .below(60)
        case .label:
            switch model.writer.state {
            case .waitingForTag: .part(0.12)
            case .writing(let percent): .part(0.12 + 0.8 * Double(percent) / 100)
            default: .below(-14)
            }
        }
    }

    /// The new screen slides in while the old one fades.
    private var transition: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(
            insertion: .offset(x: model.isMovingForward ? 60 : -60).combined(with: .opacity),
            removal: .opacity
        )
    }
}

/// A label's pixels, each drawn as a whole number of screen pixels so all look the same size.
struct LabelImage: View {
    let bitmap: Bitmap
    /// The approximate size of a label pixel, in points.
    let scale: CGFloat
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let pixel = max(1, (scale * displayScale).rounded(.down)) / displayScale
        Image(decorative: bitmap.makeImage(), scale: 1)
            .interpolation(.none)
            .resizable()
            .frame(width: CGFloat(Panel.width) * pixel, height: CGFloat(Panel.height) * pixel)
    }
}

/// A label preview inside a drawing of the module.
struct FramedLabel: View {
    let bitmap: Bitmap
    let scale: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        LabelImage(bitmap: bitmap, scale: scale)
            .accessibilityElement()
            .accessibilityLabel("Label preview")
            .accessibilityIdentifier("Label preview")
            .accessibilityAddTraits(.isImage)
            .overlay { Rectangle().strokeBorder(.black.opacity(0.12), lineWidth: 0.5).padding(-0.5) }
            .padding([.horizontal, .top], 12)
            .padding(.bottom, 28)
            .background(LinearGradient(
                colors: [Color(white: 0.99), Color(white: 0.8)], startPoint: .topLeading, endPoint: .bottomTrailing
            ), in: shape)
            .overlay { shape.strokeBorder(.white.opacity(0.9), lineWidth: 1) }
            .shadow(color: .black.opacity(0.4), radius: 26, y: 20)
    }
}

/// The wizard's progress, as one bar per step.
struct StepIndicator: View {
    let current: Int
    static let count = WizardStep.allCases.count

    var body: some View {
        VStack(spacing: 7) {
            Text("Step \(current) of \(Self.count)").font(Theme.text(.subheadline))
            HStack(spacing: 5) {
                ForEach(1...Self.count, id: \.self) { step in
                    Capsule().opacity(step <= current ? 1 : 0.25).frame(height: 4)
                }
            }
            .frame(width: 110)
            .accessibilityHidden(true)
        }
        .inked()
    }
}
