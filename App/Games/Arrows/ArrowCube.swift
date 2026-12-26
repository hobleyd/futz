import SwiftUI
import simd

/// The cube and its arrows. Drag to turn it (a flick keeps it going); tap an
/// arrow to send it off.
struct ArrowCube: View {
    let game: ArrowsGame
    let slides: [ArrowsStore.Slide]
    @Binding var motion: CubeMotion
    let onTap: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How the cube was turned when the finger went down, once it's moved
    /// enough to be a drag.
    @State private var held: simd_quatd?

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: slides.isEmpty && motion.duration == 0)) { _ in
                let now = Date()
                let view = CubeView3D(turn: motion.turn(at: now), size: geo.size, squares: game.level.size)
                Canvas { gc, _ in draw(gc, view, now) }
            }
            .contentShape(Rectangle())
            .gesture(drag(geo.size))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Cube")
            .accessibilityChildren { spoken(geo.size) }
        }
        .task(id: motion) {
            guard motion.duration > 0 else { return }
            try? await Task.sleep(for: .seconds(motion.duration))
            if !Task.isCancelled { motion = .still(motion.turn(at: .distantFuture)) }
        }
    }

    // MARK: Turning and tapping

    private func drag(_ size: CGSize) -> some Gesture {
        // A finger across half the cube turns it about a quarter.
        let radians = 3.4 / max(1, min(size.width, size.height))
        return DragGesture(minimumDistance: 0)
            .onChanged { value in
                let d = value.translation
                if held == nil {
                    guard hypot(d.width, d.height) > 9 else { return }
                    held = motion.turn(at: Date())
                }
                guard let held else { return }
                motion = .still(CubeMotion.dragged(held, by: CGSize(width: d.width * radians, height: d.height * radians)))
            }
            .onEnded { value in
                let turn = motion.turn(at: Date())
                guard held != nil else {
                    let view = CubeView3D(turn: turn, size: size, squares: game.level.size)
                    if let arrow = view.arrow(at: value.startLocation, among: game.arrows) { onTap(arrow) }
                    return
                }
                held = nil
                if reduceMotion { return }
                motion = .coasting(from: turn, velocity: CGSize(width: value.velocity.width * radians, height: value.velocity.height * radians), at: Date())
            }
    }

    /// For VoiceOver: the arrows on the face turned most towards you.
    private func spoken(_ size: CGSize) -> some View {
        let view = CubeView3D(turn: motion.turn(at: .distantFuture), size: size, squares: game.level.size)
        let face = CubeFace.all.indices.max { view.facing($0) < view.facing($1) } ?? 0
        return ForEach(game.arrows.filter { $0.face == face }) { arrow in
            let head = arrow.cells[0]
            Button("Arrow pointing \(arrow.direction), head at row \(head[0] + 1), column \(head[1] + 1), side \(CubeFace.name(face))") { onTap(arrow.id) }
        }
    }

    // MARK: Drawing

    private func draw(_ gc: GraphicsContext, _ view: CubeView3D, _ now: Date) {
        let n = CGFloat(game.level.size)
        let square = Path(CGRect(x: 0, y: 0, width: n, height: n))
        for face in CubeFace.all.indices where view.facing(face) > 0 {
            let outline = view.project(square, on: face)
            gc.fill(outline, with: .color(DrawingOffice.face.mix(with: DrawingOffice.shade, by: 0.6 * (1 - view.facing(face)))))
            var on = gc
            on.clip(to: outline)

            // The side's letter, big and faint, then the squares' middles.
            var letter = on
            letter.opacity = 0.13
            let middle = view.project(CGPoint(x: n / 2, y: n / 2), on: face)
            let across = view.project(CGPoint(x: n / 2 + 1, y: n / 2), on: face), down = view.project(CGPoint(x: n / 2, y: n / 2 + 1), on: face)
            letter.concatenate(CGAffineTransform(a: across.x - middle.x, b: across.y - middle.y, c: down.x - middle.x, d: down.y - middle.y,
                                                 tx: middle.x, ty: middle.y))
            letter.scaleBy(x: n / 100, y: n / 100)
            letter.draw(Text(CubeFace.name(face)).font(DrawingOffice.font(70, weight: .bold)).foregroundStyle(DrawingOffice.line), at: .zero)

            var dots = Path()
            for r in 0..<game.level.size {
                for c in 0..<game.level.size {
                    dots.addEllipse(in: CGRect(x: CGFloat(c) + 0.46, y: CGFloat(r) + 0.46, width: 0.08, height: 0.08))
                }
            }
            on.fill(view.project(dots, on: face), with: .color(DrawingOffice.line.opacity(0.35)))

            drawArrows(on, view, face, now)
            gc.stroke(outline, with: .color(DrawingOffice.line), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            drawSparks(gc, view, face, now)
        }
    }

    private func drawArrows(_ gc: GraphicsContext, _ view: CubeView3D, _ face: Int, _ now: Date) {
        let moving = slides.filter { $0.arrow.face == face }
        for arrow in game.arrows where arrow.face == face && !moving.contains(where: { $0.arrow.id == arrow.id }) {
            // One that's just been hit blushes too.
            let blush = moving.filter { $0.hit == arrow.id }.map { redness($0, now) }.max() ?? 0
            for part in ArrowShape.parts(arrow, along: 0) { gc.fill(view.project(part, on: face), with: ink(arrow, blush * 0.6)) }
        }
        for slide in moving {
            var gc = gc
            let u = progress(slide, now)
            var along = 0.0
            if reduceMotion {
                if slide.hit == nil { gc.opacity = 1 - u }
            } else if slide.hit != nil {
                along = ArrowShape.bump(u) * (Double(slide.clear) + ArrowShape.reach)
            } else {
                // Speeding up, till its tail's over the edge.
                along = u * (0.4 + 0.6 * u) * (Double(slide.clear + slide.arrow.cells.count) + 0.5)
            }
            for part in ArrowShape.parts(slide.arrow, along: along) { gc.fill(view.project(part, on: face), with: ink(slide.arrow, redness(slide, now))) }
        }
    }

    /// A flash along the edge where an arrow's head hits it, and a ring
    /// where one's hit another.
    private func drawSparks(_ gc: GraphicsContext, _ view: CubeView3D, _ face: Int, _ now: Date) {
        for slide in slides where slide.arrow.face == face {
            let u = progress(slide, now)
            let (dr, dc) = slide.arrow.heading
            let head = CGPoint(x: Double(slide.arrow.cells[0][1]) + 0.5, y: Double(slide.arrow.cells[0][0]) + 0.5)
            let out = Double(slide.clear) + 0.5
            let at = CGPoint(x: head.x + Double(dc) * out, y: head.y + Double(dr) * out)
            if slide.hit == nil {
                let fade = sin(.pi * u)
                var edge = Path()
                let half = 0.35 + 0.5 * u
                edge.move(to: CGPoint(x: at.x - Double(dr) * half, y: at.y - Double(dc) * half))
                edge.addLine(to: CGPoint(x: at.x + Double(dr) * half, y: at.y + Double(dc) * half))
                gc.stroke(view.project(edge, on: face), with: .color(DrawingOffice.highlighter.opacity(fade)),
                          style: StrokeStyle(lineWidth: 6, lineCap: .round))
            } else {
                let since = (u - ArrowShape.contact) / (1 - ArrowShape.contact)
                guard since > 0 else { continue }
                let r = 0.15 + 0.5 * since
                let ring = Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: 2 * r, height: 2 * r))
                gc.stroke(view.project(ring, on: face), with: .color(DrawingOffice.redPencil.opacity(1 - since)), lineWidth: 3)
            }
        }
    }

    private func progress(_ slide: ArrowsStore.Slide, _ now: Date) -> Double {
        min(max(0, now.timeIntervalSince(slide.start) / slide.duration), 1)
    }

    /// How red a miss is: at once when it hits, then fading.
    private func redness(_ slide: ArrowsStore.Slide, _ now: Date) -> Double {
        guard slide.hit != nil else { return 0 }
        let u = progress(slide, now)
        return u < ArrowShape.contact ? 0 : 1 - pow((u - ArrowShape.contact) / (1 - ArrowShape.contact), 3)
    }

    private func ink(_ arrow: CubeArrow, _ red: Double) -> GraphicsContext.Shading {
        .color(DrawingOffice.ink(arrow.id).mix(with: DrawingOffice.redPencil, by: red))
    }
}

/// An arrow's outline, in squares from its face's top left corner. It moves
/// like a snake: the body follows the head round its bends.
enum ArrowShape {
    /// How far past the last empty square an arrow gets before it's touching
    /// the one in its way.
    static let reach = 0.4
    /// How far through a miss it hits.
    static let contact = 0.3

    /// How far along a miss is, from 0 out to 1 and back, with a judder.
    static func bump(_ u: Double) -> Double {
        if u < contact { return pow(u / contact, 2) }
        let back = (u - contact) / (1 - contact)
        return pow(1 - back, 2) * (1 - 0.25 * sin(back * 4 * .pi))
    }

    /// Its body and its head, `along` from where it was dealt. Filled one at a
    /// time: as one path, where they overlap could come out as a hole.
    static func parts(_ arrow: CubeArrow, along: Double) -> [Path] {
        // Tail to head, and on in a straight line.
        var line = arrow.cells.reversed().map { CGPoint(x: Double($0[1]) + 0.5, y: Double($0[0]) + 0.5) }
        let (dr, dc) = arrow.heading
        let body = Double(line.count - 1)
        for _ in 0..<Int(along.rounded(.up)) {
            let end = line[line.count - 1]
            line.append(CGPoint(x: end.x + Double(dc), y: end.y + Double(dr)))
        }
        func at(_ s: Double) -> CGPoint {
            let i = min(max(0, Int(s)), line.count - 2), f = s - Double(i)
            return CGPoint(x: line[i].x + (line[i + 1].x - line[i].x) * f, y: line[i].y + (line[i + 1].y - line[i].y) * f)
        }
        let tail = along, head = along + body
        var spine = Path()
        spine.move(to: at(tail))
        for i in stride(from: Int(tail) + 1, to: line.count, by: 1) where Double(i) < head - 0.05 { spine.addLine(to: line[i]) }
        spine.addLine(to: at(head - 0.05))
        let bodyPath = spine.strokedPath(StrokeStyle(lineWidth: 0.22, lineCap: .round, lineJoin: .round))

        let c = at(head)
        func corner(_ forward: Double, _ side: Double) -> CGPoint {
            CGPoint(x: c.x + Double(dc) * forward - Double(dr) * side, y: c.y + Double(dr) * forward + Double(dc) * side)
        }
        var tip = Path()
        tip.move(to: corner(0.4, 0))
        tip.addLine(to: corner(-0.1, 0.34))
        tip.addLine(to: corner(-0.1, -0.34))
        tip.closeSubpath()
        return [bodyPath, tip]
    }
}
