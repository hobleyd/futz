import Observation
import SwiftUI

/// A best of your own, beaten (core/src/records.rs).
struct Record: Decodable, Equatable, Sendable {
    let title: String
    let detail: String
    /// How big a win, over 0 and up to 1: by how much, and how long the last
    /// one stood.
    let size: Double
}

/// Fireworks for a beaten best. The engine says so with the last move, which
/// may still be playing out on the screen, so it waits for the game's end to
/// be shown (`theEnd()`). Only your own games' engine tells it, not matches'.
@MainActor
@Observable
final class Celebration {
    static let shared = Celebration()

    struct Showing: Equatable, Identifiable {
        let id = UUID()
        let record: Record
    }

    private(set) var showing: Showing?
    @ObservationIgnored private var waiting: Record?
    /// Games' ends on the screen.
    @ObservationIgnored private var ends = 0

    func beat(_ record: Record) {
        waiting = record
        if ends > 0 { show() }
    }

    func endShown() {
        ends += 1
        show()
    }

    func endGone() { ends -= 1 }

    /// Off to another screen, perhaps before the end was shown.
    func leftGame() { show() }

    func done(_ id: UUID) {
        if showing?.id == id { showing = nil }
    }

    private func show() {
        guard let record = waiting else { return }
        waiting = nil
        showing = Showing(record: record)
    }
}

extension View {
    /// For whatever a game shows when it's over.
    func theEnd() -> some View {
        onAppear { Celebration.shared.endShown() }
            .onDisappear { Celebration.shared.endGone() }
    }
}

/// One firework: up, then out in a ball of sparks. Times in seconds, lengths
/// in points, places as shares of the screen.
struct Shell {
    enum Style { case ball, ring, willow }

    static let rise = 0.8

    let launch: Double
    let x: Double
    let y: Double
    let drift: Double
    let radius: Double
    let colour: Int
    let second: Int
    let sparks: Int
    let style: Style
    let turn: Double

    var burst: Double { launch + Self.rise }
    var life: Double { style == .willow ? 2.4 : 1.6 }
}

/// The fireworks for a win of `size`: more of them, bigger and for longer,
/// the bigger it is.
struct FireworkDisplay {
    /// Wins this big have a finale.
    static let finale = 0.6
    static let colours: [Color] = [
        Color(red: 1.0, green: 0.36, blue: 0.30), Color(red: 1.0, green: 0.78, blue: 0.30), Color(red: 0.42, green: 0.92, blue: 0.52),
        Color(red: 0.38, green: 0.74, blue: 1.0), Color(red: 0.80, green: 0.52, blue: 1.0), Color(red: 1.0, green: 0.56, blue: 0.80),
        Color(red: 1.0, green: 0.97, blue: 0.88),
    ]

    let shells: [Shell]
    let duration: Double

    init(size: Double) {
        let s = min(1, max(0, size))
        let count = 3 + Int(s * 27)
        let over = 1.2 + 6.3 * s
        func shell(launch: Double, big: Double) -> Shell {
            // The fancy ones are for the bigger wins.
            let fancy = Double.random(in: 0..<1)
            let style: Shell.Style = fancy < 0.3 * s ? .willow : fancy < 0.6 * s ? .ring : .ball
            return Shell(launch: launch,
                         x: Double.random(in: 0.14..<0.86),
                         y: Double.random(in: 0.14..<0.48),
                         drift: Double.random(in: -0.06..<0.06),
                         radius: (70 + 80 * s) * Double.random(in: 0.75..<1.25) * big,
                         colour: Int.random(in: 0..<Self.colours.count),
                         second: Int.random(in: 0..<Self.colours.count),
                         sparks: 26 + Int(30 * s),
                         style: style,
                         turn: Double.random(in: 0..<(2 * Double.pi)))
        }
        var all: [Shell] = []
        for i in 0..<count {
            let launch = over * (Double(i) + Double.random(in: 0..<0.6)) / Double(count)
            all.append(shell(launch: launch, big: 1))
        }
        // The biggest go out with a bang.
        if s >= Self.finale {
            for _ in 0..<(4 + Int(6 * s)) {
                all.append(shell(launch: over + Double.random(in: 0.5..<1), big: 1.25))
            }
        }
        shells = all
        duration = max(3.5, all.map { $0.burst + $0.life }.max() ?? 0)
    }

    func draw(_ gc: GraphicsContext, size: CGSize, at t: Double) {
        for shell in shells where t >= shell.launch {
            if t < shell.burst {
                drawRise(shell, gc, size: size, up: t - shell.launch)
            } else if t < shell.burst + shell.life {
                drawBurst(shell, gc, size: size, seconds: t - shell.burst)
            }
        }
    }

    /// Up, slowing as it goes, with a tail.
    private func drawRise(_ shell: Shell, _ gc: GraphicsContext, size: CGSize, up: Double) {
        func at(_ time: Double) -> CGPoint {
            let left = 1 - min(1, max(0, time / Shell.rise))
            let p = 1 - left * left
            return CGPoint(x: (shell.x + shell.drift * (1 - p)) * size.width, y: size.height + (shell.y - 1) * size.height * p)
        }
        var tail = Path()
        tail.move(to: at(up - 0.12))
        tail.addLine(to: at(up))
        gc.stroke(tail, with: .color(Self.colours[shell.colour].opacity(0.35)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        dot(gc, at(up), radius: 2, .white)
    }

    private func drawBurst(_ shell: Shell, _ gc: GraphicsContext, size: CGSize, seconds: Double) {
        let age = seconds / shell.life
        let pop = CGPoint(x: shell.x * size.width, y: shell.y * size.height)
        let willow = shell.style == .willow
        let ring = shell.style == .ring
        let fall: Double = willow ? 60 : 34
        let tail: Double = willow ? 0.22 : 0.09
        if seconds < 0.18 {
            dot(gc, pop, radius: shell.radius * 0.45, .white.opacity(0.5 * (1 - seconds / 0.18)))
        }
        let fade = pow(1 - age, 0.9)
        let line = StrokeStyle(lineWidth: 2.6 - 1.2 * age, lineCap: .round)
        for i in 0..<shell.sparks {
            // Evenly round, but each its own way out: a ball seen from the side.
            let share = Double(i) / Double(shell.sparks)
            let far: Double = ring ? 1 : sqrt(share + 0.5 / Double(shell.sparks))
            let way: Double = shell.turn + (ring ? 2 * Double.pi * share : Double(i) * Self.golden)
            let (dx, dy) = (cos(way) * shell.radius * far, sin(way) * shell.radius * far)
            func at(_ time: Double) -> CGPoint {
                let out = 1 - pow(1 - min(1, max(0, time / shell.life)), 3)
                return CGPoint(x: pop.x + dx * out, y: pop.y + dy * out + fall * time * time)
            }
            let ink = Self.colours[willow ? 1 : i % 3 == 0 ? shell.second : shell.colour]
            // Glittering as they go out.
            let dim = age > 0.55 && (i + Int(seconds * 14)) % 3 == 0
            var spark = Path()
            spark.move(to: at(max(0, seconds - tail)))
            spark.addLine(to: at(seconds))
            gc.stroke(spark, with: .color(ink.opacity(fade * (dim ? 0.35 : 1))), style: line)
        }
    }

    private func dot(_ gc: GraphicsContext, _ at: CGPoint, radius: Double, _ colour: Color) {
        gc.fill(Path(ellipseIn: CGRect(x: at.x - radius, y: at.y - radius, width: 2 * radius, height: 2 * radius)), with: .color(colour))
    }

    /// The angle a sunflower puts between its seeds.
    private static let golden = 2.399963229728653
}

/// Over everything, while there's something to celebrate; what's under it can
/// still be tapped.
struct CelebrationOverlay: View {
    private let celebration = Celebration.shared

    var body: some View {
        ZStack {
            if let showing = celebration.showing {
                FireworksView(record: showing.record) { celebration.done(showing.id) }
                    .id(showing.id)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct FireworksView: View {
    let record: Record
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var display: FireworkDisplay
    @State private var start = Date()
    @State private var up = false

    init(record: Record, onDone: @escaping () -> Void) {
        self.record = record
        self.onDone = onDone
        _display = State(initialValue: FireworkDisplay(size: record.size))
    }

    var body: some View {
        ZStack(alignment: .top) {
            if !reduceMotion {
                TimelineView(.animation) { context in
                    let t = context.date.timeIntervalSince(start)
                    Canvas { gc, size in
                        // Night falls, so they show up over a pale game too.
                        let dusk = max(0, min(1, t / 0.4, (display.duration - t) / 0.8))
                        gc.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(dusk * (0.62 + 0.16 * record.size))))
                        display.draw(gc, size: size, at: t)
                    }
                }
                .ignoresSafeArea()
                .accessibilityHidden(true)
            }
            if up { banner }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .task {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.4)) { up = true }
            AccessibilityNotification.Announcement("\(record.title). \(record.detail)").post()
            try? await Task.sleep(for: .seconds(reduceMotion ? max(5, display.duration) : display.duration))
            withAnimation(.easeOut(duration: 0.3)) { up = false }
            try? await Task.sleep(for: .seconds(0.4))
            onDone()
        }
    }

    private var banner: some View {
        VStack(spacing: 3) {
            Text(record.title)
                .font(Workshop.didot(24, bold: true))
                .foregroundStyle(Workshop.flame)
            Text(record.detail)
                .font(.subheadline)
                .foregroundStyle(Workshop.ash)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Workshop.soot.opacity(0.92), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Workshop.brass.opacity(0.6), lineWidth: 1))
        .frame(maxWidth: 420)
        .padding(.horizontal, 24)
        .padding(.top, 60)
        .transition(.scale(scale: 0.7).combined(with: .opacity))
    }
}
