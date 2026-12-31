import CoreMotion
import SwiftUI
import TapTagKit

/// The beer that fills the screen: its surface, bubbles and drops, moved by the phone's motion.
/// It isn't observable. Views that draw it run on a timeline and advance it to each frame's date,
/// so several can draw the same beer.
@MainActor
final class Beer {
    /// `nearness` goes from 0 at the back of the glass to 1 at the front.
    struct Bubble { var x, y, radius, growth, nearness, drift: Double }
    struct Drop { var x, y, vx, vy, radius: Double }

    private(set) var surface = LiquidSurface(level: -0.2)
    private(set) var bubbles: [Bubble] = []
    private(set) var drops: [Drop] = []
    /// The beer, from its surface down, in screen coordinates.
    private(set) var body = Path()
    /// The solid upper part of the foam. Its texture covers the rest.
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
    /// Points in the glass where bubbles form, and the time until each lets go of its next one.
    private var streams = (0..<9).map { index in
        (x: (Double(index) + .random(in: 0.1...0.9)) / 9, interval: Double.random(in: 0.12...0.4),
         nearness: Double.random(in: 0...1), wait: 0.0)
    }
    /// Extra foam, in points, that sloshing has whipped up along the surface.
    private var froth = [Double](repeating: 0, count: 33)
    private static let foamDepth = 18.0
    private var smoothForce = LiquidSurface.Force()
    private var lastDate: Date?
    private let motion = CMMotionManager()

    // The slabs only lean, on a soft spring. That needs none of the simulation.
    private var lean = 0.0
    private var leanSpeed = 0.0
    private var lastLeanDate: Date?

    /// How far a slab's left edge drops, and its right edge rises, in points.
    func slabLift(at date: Date) -> Double {
        guard !isCalm else { return 0 }
        if date != lastLeanDate {
            let time = min(max(lastLeanDate.map(date.timeIntervalSince) ?? 0, 0), 0.05)
            lastLeanDate = date
            let force = force(at: date), target = tanh(2.5 * force.x / max(0.3, hypot(force.x, force.y))) * 12
            for _ in 0..<4 {
                leanSpeed += (70 * (target - lean) - 9 * leanSpeed) * time / 4
                lean += leanSpeed * time / 4
            }
        }
        // Steps too small to see, so a still phone doesn't redraw.
        return (lean * 20).rounded() / 20
    }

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
            moveFroth(time)
            moveDrops(time, force)
        }
        if bubbles.isEmpty { bubbles = (0..<220).map { _ in newBubble(anywhere: true) } }
        updatePaths()
    }

    /// The surface's distance from the top of the screen at `x` points.
    private func y(at x: Double) -> Double { size.height - surface.height(at: x / size.width) * size.width }

    private func updatePaths() {
        let xs = Array(stride(from: 0, through: size.width, by: size.width / (size.width / 2).rounded(.up)))
        let surfacePoints = xs.map { CGPoint(x: $0, y: y(at: $0)) }
        let foamPoints = surfacePoints.map { CGPoint(x: $0.x, y: $0.y + foamDepth(at: $0.x / size.width) * 0.6) }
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

    /// How high bubbles rise. In an empty glass they go on out of sight, ready for the next pour.
    private func ceiling(at x: Double) -> Double {
        fill == .empty ? size.height / size.width : surface.height(at: x) - 0.03
    }

    /// Most bubbles rise in fine streams; a few are loose. Nearly all are tiny.
    private func newBubble(anywhere: Bool, stream: Int? = nil) -> Bubble {
        let source = stream ?? (Double.random(in: 0...1) < 0.75 ? Int.random(in: 0..<streams.count) : nil)
        let nearness = source.map { streams[$0].nearness } ?? .random(in: 0...1)
        let y = anywhere ? Double.random(in: 0...max(0.1, ceiling(at: 0.5))) : -0.03
        let size = source == nil ? pow(Double.random(in: 0...1), 6) * 1.6 : .random(in: 0...0.12)
        let growth = 0.22 + size * 0.35
        return Bubble(
            x: source.map { streams[$0].x + .random(in: -0.002...0.002) } ?? .random(in: 0...1), y: y,
            radius: 0.45 + nearness * 0.3 + size + growth * max(0, y), growth: growth, nearness: nearness,
            drift: .random(in: 0...6)
        )
    }

    private func moveBubbles(_ time: Double, _ force: LiquidSurface.Force) {
        let pace = isEnergetic ? 2.0 : 1
        for index in streams.indices {
            streams[index].wait -= time * pace
            if streams[index].wait <= 0 {
                streams[index].wait = streams[index].interval * .random(in: 0.85...1.15)
                if bubbles.count < 380 { bubbles.append(newBubble(anywhere: false, stream: index)) }
            }
        }
        if bubbles.count < 380, Double.random(in: 0...1) < time * 8 * pace {
            bubbles.append(newBubble(anywhere: false))
        }

        let pull = max(0.3, hypot(force.x, force.y))
        bubbles = bubbles.compactMap { bubble in
            var bubble = bubble
            let speed = (0.09 + bubble.radius * 0.13) * pace
            let rise = max(0.2, force.y / pull) * speed * time
            bubble.drift += time * 5
            // Bubbles rise against gravity, whichever way that is, and the beer carries them along.
            bubble.x += time * (
                -force.x / pull * speed + surface.flow(at: bubble.x) * 0.6 + sin(bubble.drift) * 0.004 * bubble.radius
            )
            bubble.y += rise
            // The pressure drops on the way up, so they grow.
            bubble.radius += bubble.growth * rise
            guard (-0.05...1.05).contains(bubble.x) else { return nil }
            if bubble.y > ceiling(at: bubble.x) {
                if fill != .empty, bubble.radius > 1.8 { surface.splash(at: bubble.x, strength: -0.0006) }
                return nil
            }
            return bubble
        }
    }

    /// Sloshing whips up more foam, which settles slowly.
    private func moveFroth(_ time: Double) {
        for index in froth.indices {
            let speed = abs(surface.flow(at: Double(index) / Double(froth.count - 1)))
            let target = min(speed * 45, 9)
            froth[index] += (target - froth[index]) * (1 - exp(-(target > froth[index] ? 5 : 0.7) * time))
        }
    }

    private func foamDepth(at x: Double) -> Double {
        let position = min(max(x, 0), 1) * Double(froth.count - 1), left = min(Int(position), froth.count - 2)
        let t = position - Double(left), smooth = t * t * (3 - 2 * t)
        return Self.foamDepth + froth[left] + (froth[left + 1] - froth[left]) * smooth
    }

    /// Where each slice of the foam's texture goes: leaning with the surface and as deep as the foam.
    func foamSlices() -> [(transform: CGAffineTransform, width: Double)] {
        let count = BeerTextures.foamSlices
        // Whole points, so there are no seams.
        let edges = (0...count).map { (Double($0) / Double(count) * size.width).rounded() }
        return zip(edges, edges.dropFirst()).map { left, right in
            let top = y(at: left), lean = (y(at: right) - top) / (right - left)
            let depth = foamDepth(at: (left + right) / 2 / size.width) * BeerTextures.foamReach
            return (CGAffineTransform(a: 1, b: lean, c: 0, d: depth, tx: left, ty: top), right - left)
        }
    }

    /// Slowly alternates between the two foam textures, as its bubbles pop and form.
    var foamBlend: Double {
        isCalm ? 0 : 0.5 + 0.5 * sin((lastDate?.timeIntervalSinceReferenceDate ?? 0) * 0.8)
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
    var isPaused = false
    @ViewBuilder let content: (Date) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 0.2 : nil, paused: isPaused)) { content($0.date) }
    }
}

/// The glass of beer behind the whole app.
struct BeerBackground: View {
    let beer: Beer
    /// When to burst from the label, after a successful write.
    let burstStart: Date?
    /// While labels cover the beer, so it doesn't slow down scrolling them.
    let isPaused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let sparks = (0..<90).map { _ in
        (angle: Double.random(in: 0...(2 * .pi)), distance: Double.random(in: 0.25...0.8), radius: Double.random(in: 2...6))
    }

    var body: some View {
        GeometryReader { proxy in
            BeerTimeline(isPaused: isPaused) { date in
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
        // The glass is round, so it darkens toward its sides.
        context.fill(beer.body, with: .linearGradient(
            // Eased, so no edge shows.
            Gradient(stops: (0...16).map { step in
                let x = Double(step) / 16
                return .init(color: Theme.amber.opacity(0.45 * pow(abs(2 * x - 1), 4)), location: x)
            }),
            startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)
        ))
        context.drawBubbles(of: beer) { $0.y < beer.surface.height(at: $0.x) - 0.03 }

        context.fill(beer.foam, with: .color(Theme.foam))
        let slices = beer.foamSlices()
        for (texture, opacity) in zip(BeerTextures.foam, [1, beer.foamBlend]) where opacity > 0 {
            for (image, slice) in zip(texture, slices) {
                var context = context
                context.opacity = opacity
                context.concatenate(slice.transform)
                context.draw(image, in: CGRect(x: 0, y: 0, width: slice.width, height: 1))
            }
        }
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

private extension GraphicsContext {
    @MainActor func drawBubbles(of beer: Beer, where includes: (Beer.Bubble) -> Bool) {
        // Specks, in four steps from the back of the glass to the front.
        var specks = [Path](repeating: Path(), count: 4)
        let sprite = resolve(BeerTextures.bubble)
        for bubble in beer.bubbles where includes(bubble) {
            let radius = bubble.radius
            let circle = CGRect(
                x: bubble.x * beer.size.width - radius, y: beer.size.height - bubble.y * beer.size.width - radius,
                width: radius * 2, height: radius * 2
            )
            if radius > 1.7 {
                draw(sprite, in: circle)
            } else {
                specks[min(Int(bubble.nearness * 4), 3)].addEllipse(in: circle)
            }
        }
        for (step, path) in specks.enumerated() {
            fill(path, with: .color(Theme.foam.opacity(0.3 + 0.17 * Double(step))))
        }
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

/// A stacked slab of beer that leans with the phone. It is a ready-made picture, so that
/// scrolling a stack of them costs next to nothing.
struct Slab: View {
    let size: CGSize
    /// The darker gold of slabs further back.
    var isDark = false
    @Environment(\.beer) private var beer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let picture = SlabTexture.picture(size: size, isDark: isDark)
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let lift = beer?.slabLift(at: timeline.date) ?? 0
            Image(uiImage: picture)
                // Its shadow reaches above it.
                .padding(.top, -SlabTexture.margin)
                .transformEffect(CGAffineTransform(a: 1, b: -2 * lift / max(size.width, 1), c: 0, d: 1, tx: 0, ty: lift))
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .accessibilityHidden(true)
    }
}

@MainActor
private enum SlabTexture {
    static let margin: CGFloat = 40
    private static var pictures: [Bool: UIImage] = [:]

    static func picture(size: CGSize, isDark: Bool) -> UIImage {
        let full = CGSize(width: size.width, height: size.height + margin)
        if let picture = pictures[isDark], picture.size == full { return picture }
        let picture = UIGraphicsImageRenderer(size: full).image { renderer in
            let context = renderer.cgContext
            let slab = CGRect(x: 0, y: margin, width: size.width, height: size.height)
            let path = UIBezierPath(
                roundedRect: slab, byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: 36, height: 36)
            ).cgPath
            let colors = [Theme.rgb(0xFFD65A), Theme.rgb(0xF09A12)].map { color in
                let color = isDark ? color - 0.21 : color
                return UIColor(red: max(0, color.x), green: max(0, color.y), blue: max(0, color.z), alpha: 1).cgColor
            }
            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: -4), blur: 28, color: UIColor.black.withAlphaComponent(0.25).cgColor)
            context.addPath(path)
            context.setFillColor(colors[0])
            context.fillPath()
            context.restoreGState()
            context.addPath(path)
            context.clip()
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1])!
            context.drawLinearGradient(gradient, start: slab.origin, end: CGPoint(x: 0, y: slab.maxY), options: [])
        }
        pictures[isDark] = picture
        return picture
    }
}
