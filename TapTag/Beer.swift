import CoreMotion
import SwiftUI
import TapTagKit

/// The beer that fills the screen: its surface, bubbles and drops, moved by the phone's motion.
/// It isn't observable. Views that draw it run on a timeline and advance it to each frame's date,
/// so several can draw the same beer.
@MainActor
final class Beer {
    struct Bubble { var x, y, radius, drift: Double }
    struct Drop { var x, y, vx, vy, radius: Double }

    private(set) var surface = LiquidSurface(level: -0.2)
    private(set) var bubbles: [Bubble] = []
    private(set) var drops: [Drop] = []
    /// The beer, from its surface down, in screen coordinates.
    private(set) var body = Path()
    /// The foam on top of it.
    private(set) var foam = Path()

    enum Fill: Equatable {
        case empty
        /// A part of the screen's height.
        case part(Double)
        /// Up to this many points below the status bar, to line up with the text there.
        case below(Double)
    }

    var fill = Fill.empty
    var statusBarHeight = 0.0
    /// Fizzier while a label is being written.
    var isEnergetic = false
    /// For Reduce Motion: a flat, still surface.
    var isCalm = false
    var size = CGSize.zero

    /// How much moving the phone counts compared with tilting it. A hand always shakes a little.
    private static let sensitivity = 0.3
    private var smoothForce = LiquidSurface.Force()
    private var lastDate: Date?
    private let motion = CMMotionManager()

    func startMotion() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 100
        motion.startDeviceMotionUpdates()
    }

    func stopMotion() { motion.stopDeviceMotionUpdates() }

    /// Gravity as felt inside the phone. Core Motion reports movement with the same sign as
    /// gravity, so their sum is what pulls on the beer.
    private func force(at date: Date) -> LiquidSurface.Force {
        #if DEBUG
        if let force = Self.simulatedForce(at: date) { return force }
        #endif
        guard let data = motion.deviceMotion else { return .init() }
        return .init(
            x: data.gravity.x + data.userAcceleration.x * Self.sensitivity,
            y: -(data.gravity.y + data.userAcceleration.y * Self.sensitivity),
            vertical: -data.userAcceleration.y * Self.sensitivity
        )
    }

    func advance(to date: Date) {
        guard size.width > 0, date != lastDate else { return }
        let time = min(max(lastDate.map(date.timeIntervalSince) ?? 0, 0), 0.1)
        lastDate = date

        let width = size.width, height = size.height
        surface.targetLevel = switch fill {
        case .empty: -0.2
        case .part(let part): part * height / width
        case .below(let distance): (height - statusBarHeight - distance) / width
        }
        if isCalm {
            surface.settle()
            drops = []
        } else {
            // Evens out jitter, so the surface glides instead of trembling.
            let latest = force(at: date), follow = 1 - exp(-12 * time)
            smoothForce.x += (latest.x - smoothForce.x) * follow
            smoothForce.y += (latest.y - smoothForce.y) * follow
            smoothForce.vertical += (latest.vertical - smoothForce.vertical) * follow
            let force = smoothForce
            surface.advance(by: time, force: force)
            moveBubbles(time, force)
            moveDrops(time, force)
        }
        if bubbles.isEmpty { bubbles = (0..<80).map { _ in newBubble(anywhere: true) } }
        updatePaths()
    }

    /// The surface's distance from the top of the screen at `x` points.
    private func y(at x: Double) -> Double { size.height - surface.height(at: x / size.width) * size.width }

    private func updatePaths() {
        let phase = isCalm ? 0 : (lastDate?.timeIntervalSinceReferenceDate ?? 0) * 0.7
        let xs = Array(stride(from: 0, through: size.width, by: size.width / (size.width / 2).rounded(.up)))
        let surfacePoints = xs.map { CGPoint(x: $0, y: y(at: $0)) }
        let foamPoints = zip(xs, surfacePoints).map { x, point in
            let wave = sin(x / size.width * 9 + phase) * 1.5 + sin(x / size.width * 17 - phase * 1.3)
            return CGPoint(x: x, y: point.y + 18 + wave)
        }
        body = Path { path in
            path.addLines(surfacePoints)
            path.addLine(to: CGPoint(x: size.width, y: size.height + 1))
            path.addLine(to: CGPoint(x: 0, y: size.height + 1))
            path.closeSubpath()
        }
        foam = Path { path in
            path.addLines(surfacePoints + foamPoints.reversed())
            path.closeSubpath()
        }
    }

    // MARK: Bubbles and drops, in screen widths, with y up from the bottom

    private func newBubble(anywhere: Bool) -> Bubble {
        let depth = pow(Double.random(in: 0...1), 2)
        return Bubble(
            x: .random(in: 0...1), y: anywhere ? .random(in: 0...max(0.1, surface.targetLevel)) : -0.03,
            radius: 1 + depth * 4.5, drift: .random(in: 0...6)
        )
    }

    private func moveBubbles(_ time: Double, _ force: LiquidSurface.Force) {
        let pull = max(0.3, hypot(force.x, force.y))
        for index in bubbles.indices {
            var bubble = bubbles[index]
            let speed = (0.05 + bubble.radius * 0.035) * (isEnergetic ? 2 : 1)
            bubble.drift += time * 2
            // Bubbles rise against gravity, whichever way that is.
            bubble.x += time * (-force.x / pull * speed + sin(bubble.drift) * 0.012)
            bubble.y += time * max(0.2, force.y / pull) * speed
            if bubble.y > surface.height(at: bubble.x) - 0.05 || !(-0.05...1.05).contains(bubble.x) {
                bubble = newBubble(anywhere: false)
            }
            bubbles[index] = bubble
        }
    }

    private func moveDrops(_ time: Double, _ force: LiquidSurface.Force) {
        // A hard slosh throws drops off the crests.
        let agitation = surface.agitation
        if agitation > 0.25, drops.count < 12, Double.random(in: 0...1) < (agitation - 0.25) * 2 {
            let x = Double.random(in: 0...1)
            if surface.height(at: x) > surface.level + 0.04 {
                drops.append(Drop(
                    x: x, y: surface.height(at: x), vx: .random(in: -0.2...0.2),
                    vy: .random(in: 0.3...0.7), radius: .random(in: 1.5...3.5)
                ))
            }
        }
        drops = drops.compactMap { drop in
            var drop = drop
            drop.vx += force.x * 3 * time
            drop.vy -= 3 * time
            drop.x += drop.vx * time
            drop.y += drop.vy * time
            guard (0...1).contains(drop.x) else { return nil }
            if drop.vy < 0, drop.y < surface.height(at: drop.x) {
                surface.splash(at: drop.x, strength: drop.radius * 0.001)
                return nil
            }
            return drop
        }
    }

    #if DEBUG
    /// Launch with `-tilt 0.3` (radians), or `-handheld YES` for a phone moved gently in the hand.
    private static func simulatedForce(at date: Date) -> LiquidSurface.Force? {
        let arguments = UserDefaults.standard
        if arguments.bool(forKey: "handheld") {
            let time = date.timeIntervalSinceReferenceDate
            let tilt = sin(time * 0.9) * 0.07 + sin(time * 2.3) * 0.025
            // A nudge every four seconds.
            let phase = time.truncatingRemainder(dividingBy: 4)
            let nudge = phase < 0.3 ? sin(phase / 0.3 * 2 * .pi) * 0.5 * sensitivity : 0
            return .init(x: sin(tilt) + nudge, y: cos(tilt))
        }
        let tilt = arguments.double(forKey: "tilt")
        return tilt == 0 ? nil : .init(x: sin(tilt), y: cos(tilt))
    }
    #endif
}

extension EnvironmentValues {
    @Entry var beer: Beer?
}

/// Redraws on every frame, up to 120 a second, except with Reduce Motion, where a few frames a second are enough
/// to follow the level.
struct BeerTimeline<Content: View>: View {
    @ViewBuilder let content: (Date) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 0.2 : nil)) { content($0.date) }
    }
}

/// The glass of beer behind the whole app.
struct BeerBackground: View {
    let beer: Beer
    /// When to burst from the label, after a successful write.
    let burstStart: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let sparks = (0..<90).map { _ in
        (angle: Double.random(in: 0...(2 * .pi)), distance: Double.random(in: 0.25...0.8), radius: Double.random(in: 2...6))
    }

    var body: some View {
        GeometryReader { proxy in
            BeerTimeline { date in
                Canvas { context, size in
                    beer.size = size
                    beer.statusBarHeight = proxy.safeAreaInsets.top
                    beer.advance(to: date)
                    draw(in: context, size: size)
                    if !reduceMotion { drawBurst(in: context, size: size, date: date) }
                }
            }
            .background(Theme.background)
            .ignoresSafeArea()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(in context: GraphicsContext, size: CGSize) {
        let surface = size.height - beer.surface.level * size.width
        context.fill(beer.body, with: .linearGradient(
            Gradient(colors: Theme.beer),
            startPoint: CGPoint(x: 0, y: surface), endPoint: CGPoint(x: 0, y: max(size.height, surface + 1))
        ))
        for bubble in beer.bubbles where bubble.y < beer.surface.height(at: bubble.x) - 0.05 {
            let circle = circle(bubble.x, bubble.y, bubble.radius, size)
            context.fill(circle, with: .color(.white.opacity(0.22)))
            context.stroke(circle, with: .color(.white.opacity(0.3)), lineWidth: 0.7)
        }
        context.fill(beer.foam, with: .color(Theme.foam))
        for drop in beer.drops {
            context.fill(circle(drop.x, drop.y, drop.radius, size), with: .color(Theme.beer[0]))
        }
    }

    private func drawBurst(in context: GraphicsContext, size: CGSize, date: Date) {
        guard let burstStart else { return }
        let age = date.timeIntervalSince(burstStart) / 1.8
        guard (0..<1).contains(age) else { return }
        let reach = 1 - pow(1 - age, 3)
        for spark in Self.sparks {
            let distance = spark.distance * reach
            let x = 0.5 + cos(spark.angle) * distance
            let y = size.height * 0.58 / size.width + sin(spark.angle) * distance - 0.3 * age * age
            context.fill(circle(x, y, spark.radius * (1 - age * 0.5), size), with: .color(Theme.foam.opacity(1 - age)))
        }
    }

    private func circle(_ x: Double, _ y: Double, _ radius: Double, _ size: CGSize) -> Path {
        Path(ellipseIn: CGRect(
            x: x * size.width - radius, y: size.height - y * size.width - radius, width: radius * 2, height: radius * 2
        ))
    }
}

/// Recolors light text wherever the beer is behind it, so it stays readable as the beer moves.
private struct Inked: ViewModifier {
    @Environment(\.beer) private var beer

    func body(content: Content) -> some View {
        content
            .overlay {
                if let beer {
                    GeometryReader { proxy in
                        let origin = proxy.frame(in: .global).origin
                        BeerTimeline { date in
                            Canvas { context, _ in
                                beer.advance(to: date)
                                context.translateBy(x: -origin.x, y: -origin.y)
                                context.fill(beer.body, with: .color(Theme.ink))
                            }
                        }
                    }
                    .blendMode(.sourceAtop)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .compositingGroup()
    }
}

extension View {
    func inked() -> some View { modifier(Inked()) }
}

/// A stacked slab of beer. Its top edge moves with the beer.
struct Slab: View {
    /// How many slabs are in front. Those further back are a darker gold.
    let depth: Int
    @Environment(\.beer) private var beer

    var body: some View {
        BeerTimeline { date in
            SlabShape(surface: surface(at: date))
                .fill(LinearGradient(colors: Theme.beer, startPoint: .top, endPoint: .bottom))
                .brightness(-0.07 * Double(min(depth, 3)))
                .shadow(color: .black.opacity(0.25), radius: 14, y: -4)
        }
    }

    private func surface(at date: Date) -> LiquidSurface {
        beer?.advance(to: date)
        return beer?.surface ?? LiquidSurface()
    }
}

private struct SlabShape: Shape {
    let surface: LiquidSurface
    private let radius = 36.0

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            let steps = max(1, Int(rect.width))
            for step in 0...steps {
                let x = Double(step) / Double(steps) * rect.width
                let edge = max(0, radius - min(x, rect.width - x))
                let corner = radius - (radius * radius - edge * edge).squareRoot()
                // A gentler version of the full-screen beer, so the slabs keep their shape.
                let lift = tanh(surface.offset(at: x / rect.width) * 5) * 12
                path.addLine(to: CGPoint(x: rect.minX + x, y: rect.minY + corner - lift))
            }
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}
