import Foundation

/// How long people take. The store holds a bus until the last one's on, so
/// both it and the view go by this.
enum WalkTiming {
    /// From the front of the queue onto the bus.
    static let board = 0.5
}

/// Someone moving up their queue, in places from the front (0). When the
/// queue moves again before they've got there, the next walk carries on at
/// the speed this one had reached, so a steady stream of boarding is a steady
/// walk, not a stop and start for each person who gets on.
struct QueueWalk {
    let from: Double
    /// Places a second at the start: negative is forwards.
    var speed = 0.0
    let to: Double
    let start: Date

    /// People further back are slower to respond, so a move ripples down the queue.
    private var quickness: Double { 14 / (1 + 0.04 * to) }

    /// Until they're as good as there.
    var duration: Double { 8 / quickness }

    // A critically damped spring: it eases in without overshooting.
    private func motion(_ now: Date) -> (place: Double, speed: Double) {
        let t = max(0, now.timeIntervalSince(start)), q = quickness
        let a = from - to, b = speed + q * a
        let fade = exp(-q * t)
        return (to + (a + b * t) * fade, (b - q * (a + b * t)) * fade)
    }

    func place(at now: Date) -> Double { motion(now).place }
    func speed(at now: Date) -> Double { motion(now).speed }
}

/// Someone walking from the front of their queue onto a bus.
struct BoardingWalk {
    /// Their place in the queue as they set off: they may still have been moving up.
    let from: Double
    let start: Date

    /// How far they've got, 0 to 1: quickly up to a walk, slowing a little to step on.
    func progress(at now: Date) -> Double {
        let t = min(1, max(0, now.timeIntervalSince(start) / WalkTiming.board))
        let (up, down) = (0.15, 0.3)
        let top = 1 / (1 - up / 2 - down / 2)
        if t < up { return top * t * t / (2 * up) }
        if t <= 1 - down { return top * (t - up / 2) }
        return 1 - top * (1 - t) * (1 - t) / (2 * down)
    }

    /// Along the pavement, then down into the bus.
    static func point(_ p: Double, from o: CGPoint, to end: CGPoint) -> CGPoint {
        let t = CGFloat(p), u = 1 - t
        let (w0, w1, w2, w3) = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
        let mid = o.x + (end.x - o.x) * 0.5
        return CGPoint(x: w0 * o.x + w1 * mid + (w2 + w3) * end.x, y: (w0 + w1 + w2) * o.y + w3 * end.y)
    }
}
