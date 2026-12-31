import Foundation

/// The surface of beer in a glass the width of the screen, simulated as shallow water.
///
/// Lengths are in screen widths. The surface height at each column is `level + offsets[column]`.
/// Gravity and movement push the beer sideways between columns, so tilting, sloshing and
/// reflections off the walls all come from the same two equations, and no beer is lost.
public struct LiquidSurface: Sendable {
    public static let columns = 96

    /// The forces on the beer, in g. Upright and still, that is `(0, 1)`: x to the right, y down.
    public struct Force: Equatable, Sendable {
        public var x: Double
        public var y: Double
        /// The part of `y` that comes from moving the phone up or down, not from gravity.
        public var vertical: Double

        public init(x: Double = 0, y: Double = 1, vertical: Double = 0) {
            self.x = x
            self.y = y
            self.vertical = vertical
        }
    }

    /// The average height of the surface.
    public private(set) var level: Double
    public var targetLevel: Double
    /// Each column's height above the average. They always add up to zero.
    public private(set) var offsets = [Double](repeating: 0, count: columns)
    /// Sideways speed between columns. The first and last are the walls, so they stay zero.
    private var flow = [Double](repeating: 0, count: columns + 1)

    /// Stable only while 4·stiffness·(step·columns)² + 8·viscosity·step·columns² stays below 4.
    private static let step = 1.0 / 960
    /// Wave speed squared. It makes one slosh across the glass and back take about 0.7 seconds.
    private static let stiffness = 7.5
    /// Calms a slosh within about a second and a half.
    private static let drag = 4.0
    /// Rounds off ripples too fine to look like beer.
    private static let viscosity = 0.04
    /// Small tilts are followed exactly. Larger ones level off here, so the beer never leaves its place.
    private static let steepest = 0.28
    private static let highest = 0.25
    private var leftover = 0.0

    public init(level: Double = 0) {
        self.level = level
        targetLevel = level
    }

    /// The surface height at `x`, from 0 to 1 across the glass.
    public func height(at x: Double) -> Double { level + offset(at: x) }

    /// The height above the average at `x`, on a smooth (Catmull–Rom) curve through the columns.
    public func offset(at x: Double) -> Double {
        let last = Self.columns - 1
        let position = min(max(x, 0), 1) * Double(Self.columns) - 0.5
        let left = min(max(Int(position), 0), last - 1), t = position - Double(left)
        let start = offsets[left], end = offsets[left + 1]
        // Past the walls, the curve carries on straight.
        let before = left > 0 ? offsets[left - 1] : 2 * start - end
        let after = left + 2 <= last ? offsets[left + 2] : 2 * end - start
        return start + 0.5 * t * (end - before + t * (
            2 * before - 5 * start + 4 * end - after + t * (3 * (start - end) + after - before)
        ))
    }

    /// The sideways speed of the beer at `x`, positive to the right.
    public func flow(at x: Double) -> Double {
        let position = min(max(x, 0), 1) * Double(Self.columns)
        let left = min(Int(position), Self.columns - 1)
        return flow[left] + (flow[left + 1] - flow[left]) * (position - Double(left))
    }

    /// How fast the surface is moving, from 0 when still.
    public var agitation: Double {
        (flow.reduce(0) { $0 + $1 * $1 } / Double(Self.columns)).squareRoot()
    }

    public mutating func advance(by time: Double, force: Force) {
        // After a pause, carry on from where the beer was instead of catching up.
        leftover += min(max(time, 0), 0.1)
        while leftover >= Self.step {
            leftover -= Self.step
            advanceOnce(force)
        }
    }

    /// Moves straight to a flat surface at the target level.
    public mutating func settle() {
        level = targetLevel
        offsets = offsets.map { _ in 0 }
        flow = flow.map { _ in 0 }
    }

    /// Pushes the surface down at `x`, as a falling drop does.
    public mutating func splash(at x: Double, strength: Double) {
        for column in offsets.indices {
            let distance = (center(column) - x) / 0.06
            offsets[column] -= strength * exp(-distance * distance)
        }
        conserve()
    }

    private func center(_ column: Int) -> Double { (Double(column) + 0.5) / Double(Self.columns) }

    private mutating func advanceOnce(_ force: Force) {
        let dt = Self.step, n = Self.columns, dx = 1 / Double(n)
        // Lying flat there is almost no pull along the screen; a minimum keeps the surface defined.
        let down = min(max(force.y, 0.45), 2)
        let jolt = min(max(force.vertical, -2), 2)
        let sideways = Self.steepest * tanh(force.x / down / Self.steepest) * down

        let old = flow
        for face in 1..<n {
            let slope = (offsets[face] - offsets[face - 1]) / dx
            let spread = (old[face - 1] - 2 * old[face] + old[face + 1]) / (dx * dx)
            flow[face] += dt * (Self.stiffness * (sideways - down * slope) - Self.drag * old[face] + Self.viscosity * spread)
        }
        let rise = (targetLevel - level) * (1 - exp(-3.5 * dt))
        level += rise
        for column in 0..<n {
            offsets[column] -= dt * (flow[column + 1] - flow[column]) / dx
            // Beer is poured into the middle, and moving up and down makes it swell there.
            let swell = cos(2 * .pi * center(column))
            offsets[column] -= swell * (rise * 0.2 + jolt * dt * 0.15)
        }
        conserve()
    }

    private mutating func conserve() {
        for column in offsets.indices {
            offsets[column] = min(max(offsets[column], -Self.highest), Self.highest)
        }
        let mean = offsets.reduce(0, +) / Double(Self.columns)
        for column in offsets.indices { offsets[column] -= mean }
    }
}
