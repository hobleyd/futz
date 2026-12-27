import SwiftUI
import simd

/// A face of the cube, which reaches from -1 to 1 along each axis (x right, y
/// up, z towards you). Faces are numbered as the engine's: front, right,
/// back, left, top, bottom, before any turning, and laid out the same way
/// (core/src/arrows/cube.rs).
struct CubeFace {
    let normal: SIMD3<Double>
    let right: SIMD3<Double>
    let up: SIMD3<Double>

    static let all: [CubeFace] = [
        CubeFace(normal: [0, 0, 1], right: [1, 0, 0], up: [0, 1, 0]),
        CubeFace(normal: [1, 0, 0], right: [0, 0, -1], up: [0, 1, 0]),
        CubeFace(normal: [0, 0, -1], right: [-1, 0, 0], up: [0, 1, 0]),
        CubeFace(normal: [-1, 0, 0], right: [0, 0, 1], up: [0, 1, 0]),
        CubeFace(normal: [0, 1, 0], right: [1, 0, 0], up: [0, 0, -1]),
        CubeFace(normal: [0, -1, 0], right: [1, 0, 0], up: [0, 0, 1]),
    ]

    /// Which way another face is, going over the edge to it, as (x, y) on this one.
    func way(to other: CubeFace) -> CGSize {
        CGSize(width: dot(other.normal, right), height: -dot(other.normal, up))
    }

    /// What a face is called: a letter, drawn on it.
    static func name(_ i: Int) -> String { ["A", "B", "C", "D", "E", "F"][i] }

    /// The turn that brings this face round to you, the right way up, a
    /// little askew so its neighbours show.
    var facing: simd_quatd {
        let square = simd_quatd(simd_double3x3(rows: [right, up, normal]))
        return simd_quatd(angle: 0.38, axis: [1, 0, 0]) * simd_quatd(angle: -0.45, axis: [0, 1, 0]) * square
    }
}

/// The cube as it's seen: turned, in perspective, on a screen of some size.
/// Places on a face are in squares from its top left corner.
struct CubeView3D {
    /// How far away you are, in half cubes.
    static let distance = 6.0

    let turn: simd_quatd
    let size: CGSize
    /// Squares along an edge.
    let squares: Int
    /// How many times bigger than when the whole cube fits.
    var zoom = 1.0

    static func clamped(zoom: Double) -> Double { min(max(zoom, 1), 4) }

    private var scale: Double { min(size.width, size.height) / 2 / 1.76 * zoom }

    /// How squarely a face is turned to you: 1 is face on; 0 or less, it's out of sight.
    func facing(_ face: Int) -> Double {
        let z = turn.act(CubeFace.all[face].normal).z
        return z * Self.distance > 1 ? z : 0
    }

    func project(_ p: CGPoint, on face: Int) -> CGPoint {
        let f = CubeFace.all[face], n = Double(squares)
        let at = turn.act(f.normal + f.right * (2 * p.x / n - 1) - f.up * (2 * p.y / n - 1))
        let k = scale * Self.distance / (Self.distance - at.z)
        return CGPoint(x: size.width / 2 + at.x * k, y: size.height / 2 - at.y * k)
    }

    func project(_ path: Path, on face: Int) -> Path {
        var out = Path()
        path.forEach { element in
            switch element {
            case let .move(to): out.move(to: project(to, on: face))
            case let .line(to): out.addLine(to: project(to, on: face))
            case let .quadCurve(to, c): out.addQuadCurve(to: project(to, on: face), control: project(c, on: face))
            case let .curve(to, a, b): out.addCurve(to: project(to, on: face), control1: project(a, on: face), control2: project(b, on: face))
            case .closeSubpath: out.closeSubpath()
            }
        }
        return out
    }

    /// The place on the cube under a point of the screen, if it's on it.
    func place(at point: CGPoint) -> (face: Int, at: CGPoint)? {
        let eye = SIMD3(0, 0, Self.distance)
        let through = SIMD3((point.x - size.width / 2) / scale, (size.height / 2 - point.y) / scale, 0)
        // Turned back the other way, so the cube's square on.
        let from = turn.inverse.act(eye), along = turn.inverse.act(through - eye)
        for (i, f) in CubeFace.all.enumerated() where facing(i) > 0 {
            let p = from + along * ((1 - dot(f.normal, from)) / dot(f.normal, along))
            let x = dot(p, f.right), y = -dot(p, f.up)
            if abs(x) <= 1, abs(y) <= 1 {
                return (i, CGPoint(x: (x + 1) / 2 * Double(squares), y: (y + 1) / 2 * Double(squares)))
            }
        }
        return nil
    }

    /// The arrow under a point of the screen: the nearest, if a finger's
    /// landed just beside it.
    func arrow(at point: CGPoint, among arrows: [CubeArrow]) -> Int? {
        guard let (face, at) = place(at: point) else { return nil }
        var best: (id: Int, away: Double)?
        for arrow in arrows {
            for cell in arrow.cells where cell[0] == face {
                let dx = Double(cell[2]) + 0.5 - at.x, dy = Double(cell[1]) + 0.5 - at.y
                let away = hypot(dx, dy)
                if away < best?.away ?? 1.1 { best = (arrow.id, away) }
            }
        }
        return best?.id
    }
}

/// How the cube's turned over time: still, coasting after a flick, or
/// turning to show a face.
struct CubeMotion: Equatable {
    private enum Kind: Equatable {
        case still
        /// Round `axis`, `speed` radians a second at first, slowing.
        case coasting(axis: SIMD3<Double>, speed: Double)
        case turning(to: simd_quatd)
    }

    private let kind: Kind
    private let from: simd_quatd
    private let start: Date
    /// How long till it's still.
    let duration: Double

    private static let drag = 3.5

    static func still(_ turn: simd_quatd) -> CubeMotion {
        CubeMotion(kind: .still, from: turn, start: .distantPast, duration: 0)
    }

    /// Carries on after a flick, `velocity` in radians a second across the screen.
    static func coasting(from turn: simd_quatd, velocity: CGSize, at start: Date) -> CubeMotion {
        let speed = min(hypot(velocity.width, velocity.height), 9)
        guard speed > 0.3 else { return still(turn) }
        return CubeMotion(kind: .coasting(axis: normalize([velocity.height, velocity.width, 0]), speed: speed),
                          from: turn, start: start, duration: 1.6)
    }

    static func turning(from turn: simd_quatd, to end: simd_quatd, at start: Date) -> CubeMotion {
        CubeMotion(kind: .turning(to: end), from: turn, start: start, duration: 0.55)
    }

    func turn(at now: Date) -> simd_quatd {
        let t = min(max(0, now.timeIntervalSince(start)), duration)
        switch kind {
        case .still:
            return from
        case let .coasting(axis, speed):
            return simd_quatd(angle: speed / Self.drag * (1 - exp(-Self.drag * t)), axis: axis) * from
        case let .turning(end):
            let u = t / duration
            return simd_slerp(from, end, u * u * (3 - 2 * u))
        }
    }

    /// `turn`, dragged across the screen by this many radians.
    static func dragged(_ turn: simd_quatd, by d: CGSize) -> simd_quatd {
        let angle = hypot(d.width, d.height)
        guard angle > 0 else { return turn }
        return (simd_quatd(angle: angle, axis: normalize([d.height, d.width, 0])) * turn).normalized
    }
}
