import Foundation
import Testing
@testable import TapTagKit

struct LiquidTests {
    private func run(_ surface: inout LiquidSurface, seconds: Double, force: LiquidSurface.Force) {
        for _ in 0..<Int(seconds * 60) { surface.advance(by: 1.0 / 60, force: force) }
    }

    private func volumeError(_ surface: LiquidSurface) -> Double { abs(surface.offsets.reduce(0, +)) }

    @Test func staysFlatWhenUprightAndStill() {
        var surface = LiquidSurface(level: 1)
        run(&surface, seconds: 2, force: .init())
        #expect(surface.offsets.allSatisfy { abs($0) < 1e-9 })
    }

    /// Beer stays level with the ground, so on screen it slopes by the tilt and is deeper on the low side.
    @Test(arguments: [-0.1, 0.05, 0.1]) func settlesLevelWithTheGround(tilt: Double) {
        var surface = LiquidSurface(level: 1)
        run(&surface, seconds: 10, force: .init(x: sin(tilt), y: cos(tilt)))
        let slope = (surface.height(at: 0.9) - surface.height(at: 0.1)) / 0.8
        #expect(abs(slope - tan(tilt)) < 0.01)
        #expect(volumeError(surface) < 1e-9)
    }

    /// Drawn every two points, the moving surface has no visible corners.
    @Test func surfaceIsSmooth() {
        var surface = LiquidSurface(level: 1)
        for frame in 0..<240 {
            surface.advance(by: 1.0 / 120, force: .init(x: sin(Double(frame) * 0.08) * 0.3))
            if frame == 100 { surface.splash(at: 0.4, strength: 0.004) }
            let slopes = (0..<200).map { (surface.height(at: Double($0 + 1) / 200) - surface.height(at: Double($0) / 200)) * 200 }
            let sharpest = zip(slopes, slopes.dropFirst()).map { abs($0 - $1) }.max()!
            #expect(sharpest < 0.05)
        }
    }

    @Test func flowsTowardTheLowSideAndStopsAtTheWalls() {
        var surface = LiquidSurface(level: 1)
        run(&surface, seconds: 0.1, force: .init(x: 0.2))
        #expect(surface.flow(at: 0.5) > 0.01)
        #expect(surface.flow(at: 0) == 0 && surface.flow(at: 1) == 0)
        run(&surface, seconds: 10, force: .init(x: 0.2))
        #expect(abs(surface.flow(at: 0.5)) < 0.001)
    }

    @Test func largeTiltsLevelOff() {
        var surface = LiquidSurface(level: 1)
        run(&surface, seconds: 6, force: .init(x: sin(1.2), y: cos(1.2)))
        let slope = (surface.height(at: 0.9) - surface.height(at: 0.1)) / 0.8
        #expect(slope > 0.2 && slope < 0.29)
    }

    @Test func sloshesPastLevelThenCalmsDown() {
        var surface = LiquidSurface(level: 1)
        run(&surface, seconds: 8, force: .init(x: 0.3))
        var lowest = 0.0
        for _ in 0..<60 {
            surface.advance(by: 1.0 / 60, force: .init())
            lowest = min(lowest, surface.offsets.last!)
        }
        #expect(lowest < -0.015 && lowest > -0.07, "it should swing a little to the other side")
        run(&surface, seconds: 1.5, force: .init())
        #expect(surface.offsets.allSatisfy { abs($0) < 0.002 })
    }

    @Test func survivesHardShaking() {
        var surface = LiquidSurface(level: 1)
        for frame in 0..<1200 {
            let push = sin(Double(frame) * 0.9) * 6
            surface.advance(by: frame % 50 == 0 ? 5 : 1.0 / 60, force: .init(x: push, y: 1 + push, vertical: push))
            surface.splash(at: 0.3, strength: 0.05)
            #expect(surface.offsets.allSatisfy { $0.isFinite && abs($0) <= 1 })
            #expect(volumeError(surface) < 1e-9)
        }
        run(&surface, seconds: 12, force: .init())
        #expect(surface.offsets.allSatisfy { abs($0) < 0.002 })
    }

    @Test func lyingFlatOrUpsideDownStaysCalm() {
        for y in [0.0, -1.0] {
            var surface = LiquidSurface(level: 1)
            run(&surface, seconds: 5, force: .init(x: 0.02, y: y))
            #expect(surface.offsets.allSatisfy { abs($0) < 0.05 })
        }
    }

    @Test func poursToTheTargetLevel() {
        var surface = LiquidSurface(level: 0)
        surface.targetLevel = 1.2
        run(&surface, seconds: 0.3, force: .init())
        #expect(surface.level > 0.3 && surface.level < 1.2)
        #expect(surface.agitation > 0.001)
        run(&surface, seconds: 8, force: .init())
        #expect(abs(surface.level - 1.2) < 0.001)
        surface.targetLevel = 0.5
        surface.settle()
        #expect(surface.level == 0.5 && surface.agitation == 0)
    }
}
