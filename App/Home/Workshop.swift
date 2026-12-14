import SwiftUI

/// The home page's look: idle hands are the devil's workshop. Soot and
/// oxblood, embers drifting up, brass fittings, set in Didot.
enum Workshop {
    static let soot = Color(red: 0.06, green: 0.04, blue: 0.04)
    static let char = Color(red: 0.13, green: 0.08, blue: 0.07)
    static let oxblood = Color(red: 0.30, green: 0.05, blue: 0.05)
    static let ember = Color(red: 1.00, green: 0.42, blue: 0.14)
    static let flame = Color(red: 1.00, green: 0.72, blue: 0.32)
    static let ash = Color(red: 0.95, green: 0.90, blue: 0.84)
    static let smoke = Color(red: 0.72, green: 0.64, blue: 0.58)
    static let brass = Color(red: 0.82, green: 0.63, blue: 0.33)

    static func didot(_ size: CGFloat, bold: Bool = false, italic: Bool = false) -> Font {
        .custom(italic ? "Didot-Italic" : bold ? "Didot-Bold" : "Didot", size: size)
    }
}

/// Soot above, the forge's glow below, and embers rising off it. With Reduce
/// Motion on, the embers hold still.
struct WorkshopBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            LinearGradient(colors: [Workshop.soot, Workshop.char, Workshop.oxblood],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Workshop.ember.opacity(0.28), .clear],
                           center: .bottom, startRadius: 10, endRadius: 520)
            TimelineView(.animation(paused: reduceMotion)) { context in
                Canvas { gc, size in
                    drawEmbers(gc, size: size, t: reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate)
                }
            }
            .allowsHitTesting(false)
        }
        .ignoresSafeArea()
    }

    /// Each ember rises at its own pace, swaying, fading as it goes. Their
    /// paths come from a fixed seed, so they're the same every visit.
    private func drawEmbers(_ gc: GraphicsContext, size: CGSize, t: Double) {
        var seed: UInt64 = 0xF1A3E
        func next() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 33) / Double(1 << 31)
        }
        for _ in 0..<34 {
            let x0 = next(), phase = next(), speed = 0.025 + next() * 0.05, sway = 8 + next() * 22, r = 0.8 + next() * 1.8
            let rise = (phase + t * speed).truncatingRemainder(dividingBy: 1)
            let y = size.height * (1.05 - rise * 1.1)
            let x = size.width * x0 + sin(t * 0.9 + phase * 12) * sway
            let fade = rise < 0.15 ? rise / 0.15 : 1 - (rise - 0.15) / 0.85
            let glow = CGRect(x: x - r * 3, y: y - r * 3, width: r * 6, height: r * 6)
            gc.fill(Path(ellipseIn: glow), with: .color(Workshop.ember.opacity(0.10 * fade)))
            gc.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                    with: .color(Workshop.flame.opacity(0.75 * fade)))
        }
    }
}

/// A card that sinks a little under your finger.
struct WorkshopPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(.spring(duration: 0.2, bounce: 0.3), value: configuration.isPressed)
    }
}
