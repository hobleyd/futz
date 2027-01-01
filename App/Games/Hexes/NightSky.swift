import SwiftUI

/// Hexes' look: a witch's night. Jewel-bright tiles on a honeycomb of dark
/// glass under a starry sky; ten of a colour and they fly off to join the
/// stars.
enum NightSky {
    static let midnight = Color(red: 0.05, green: 0.04, blue: 0.16)
    static let dusk = Color(red: 0.20, green: 0.10, blue: 0.36)
    static let horizon = Color(red: 0.42, green: 0.17, blue: 0.45)
    static let moon = Color(red: 1.00, green: 0.95, blue: 0.80)
    static let starlight = Color(red: 0.86, green: 0.82, blue: 1.00)
    static let mist = Color(red: 0.66, green: 0.62, blue: 0.82)
    static let glass = Color(red: 0.10, green: 0.08, blue: 0.24)

    static func font(_ size: CGFloat, weight: Font.Weight = .semibold, italic: Bool = false) -> Font {
        let font = Font.system(size: size, weight: weight, design: .serif)
        return italic ? font.italic() : font
    }
}

/// A colour of tile: a gem, with a name and a symbol, so tiles can be told
/// apart without telling colours apart. The engine numbers them 0–9.
struct Gem {
    let name: String
    let symbol: String
    let color: Color

    static let all: [Gem] = [
        Gem(name: "Ruby", symbol: "heart.fill", color: Color(red: 0.92, green: 0.16, blue: 0.32)),
        Gem(name: "Sapphire", symbol: "drop.fill", color: Color(red: 0.20, green: 0.44, blue: 0.98)),
        Gem(name: "Emerald", symbol: "leaf.fill", color: Color(red: 0.12, green: 0.76, blue: 0.42)),
        Gem(name: "Citrine", symbol: "sun.max.fill", color: Color(red: 1.00, green: 0.84, blue: 0.22)),
        Gem(name: "Amethyst", symbol: "moon.fill", color: Color(red: 0.64, green: 0.34, blue: 0.95)),
        Gem(name: "Amber", symbol: "flame.fill", color: Color(red: 1.00, green: 0.52, blue: 0.10)),
        Gem(name: "Turquoise", symbol: "snowflake", color: Color(red: 0.10, green: 0.82, blue: 0.86)),
        Gem(name: "Rose Quartz", symbol: "star.fill", color: Color(red: 1.00, green: 0.52, blue: 0.74)),
        Gem(name: "Moonstone", symbol: "sparkle", color: Color(red: 0.88, green: 0.90, blue: 0.97)),
        Gem(name: "Copper", symbol: "bolt.fill", color: Color(red: 0.70, green: 0.40, blue: 0.22)),
    ]

    static func of(_ n: Int) -> Gem { all[((n % all.count) + all.count) % all.count] }
}

/// A pointy-topped hexagon filling its frame (√3 wide to 2 tall makes it regular).
struct Hexagon: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            let (cx, cy) = (rect.midX, rect.midY)
            let (hw, hh) = (rect.width / 2, rect.height / 2)
            p.move(to: CGPoint(x: cx, y: cy - hh))
            p.addLine(to: CGPoint(x: cx + hw, y: cy - hh / 2))
            p.addLine(to: CGPoint(x: cx + hw, y: cy + hh / 2))
            p.addLine(to: CGPoint(x: cx, y: cy + hh))
            p.addLine(to: CGPoint(x: cx - hw, y: cy + hh / 2))
            p.addLine(to: CGPoint(x: cx - hw, y: cy - hh / 2))
            p.closeSubpath()
        }
    }
}

/// One tile on its own, seen from above and a little in front unless
/// `outline` says otherwise. `radius` is centre to corner; `thickness` how much
/// edge shows. The middle of its face is the middle of its frame.
struct HexTile: View {
    let colour: Int
    let radius: CGFloat
    let thickness: CGFloat
    var symbol = false
    var outline = HexOutline.home

    var body: some View {
        let width = radius * sqrt(3), height = radius * 2 * outline.depth + thickness
        // Room for the edge, and for corners that stick out as it's turned.
        let margin = radius * 0.3 + thickness
        Canvas { gc, size in
            gc.hexTile(colour, at: CGPoint(x: size.width / 2, y: size.height / 2), radius: radius, thickness: thickness, symbol: symbol, outline: outline)
        }
        .padding(-margin)
        .frame(width: width, height: height)
    }
}

extension GraphicsContext {
    /// One tile, seen as `outline` is: a faceted gem face about `center`, and
    /// its edge below. The edge is all that shows of a tile with others on it,
    /// so it's nearly as bright as the face, with a dark line round it to part
    /// it from the next. The top tile of a stack shows its gem's symbol.
    func hexTile(_ colour: Int, at center: CGPoint, radius: CGFloat, thickness: CGFloat, symbol: Bool, outline: HexOutline) {
        let gem = Gem.of(colour)
        let color = gem.color
        func down(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: p.y + thickness) }

        // The sides that show, darker the more they face right, away from the light.
        for edge in outline.front {
            let a = outline.corner(edge.corner, at: center, radius: radius)
            let b = outline.corner(edge.corner + 1, at: center, radius: radius)
            fill(Path(polygon: [a, b, down(b), down(a)]), with: .color(color.mix(with: .black, by: 0.17 + 0.14 * Double(edge.right))))
        }
        // A dark line round them, which the face covers the top of.
        let rim = outline.rim(at: center, radius: radius)
        var edge = Path()
        edge.addLines(Array(rim.prefix(1)) + rim.map(down) + Array(rim.suffix(1)))
        stroke(edge, with: .color(color.mix(with: .black, by: 0.72)), style: StrokeStyle(lineWidth: max(1, radius * 0.055), lineJoin: .round))

        let corner = CGSize(width: radius * sqrt(3) / 2, height: radius * outline.depth)
        fill(Path(polygon: outline.points(at: center, radius: radius)),
             with: .linearGradient(Gradient(colors: [color.mix(with: .white, by: 0.35), color, color.mix(with: .black, by: 0.2)]),
                                   startPoint: CGPoint(x: center.x - corner.width, y: center.y - corner.height),
                                   endPoint: CGPoint(x: center.x + corner.width, y: center.y + corner.height)))
        stroke(Path(polygon: outline.points(at: center, radius: radius * 0.79)), with: .color(.white.opacity(0.45)), lineWidth: max(0.75, radius * 0.05))
        // The front of the face, where the light catches it.
        var front = Path()
        front.addLines(rim)
        stroke(front, with: .color(color.mix(with: .white, by: 0.55)), style: StrokeStyle(lineWidth: max(0.75, radius * 0.045), lineJoin: .round))

        guard symbol else { return }
        // It lies on the face, but stays the right way up.
        var face = self
        face.translateBy(x: center.x, y: center.y)
        face.scaleBy(x: 1, y: outline.depth / HexSpin.squash)
        let image = Text(Image(systemName: gem.symbol)).font(.system(size: radius * 0.62, weight: .bold))
        face.draw(image.foregroundStyle(Color.black.opacity(0.3)), at: CGPoint(x: 0, y: 1))
        face.draw(image.foregroundStyle(Color.white.opacity(0.85)), at: .zero)
    }
}

extension Path {
    /// Straight from each point to the next, and back to the first.
    init(polygon points: [CGPoint]) {
        self.init()
        addLines(points)
        closeSubpath()
    }
}

/// The night: deep blue overhead, plum at the horizon, a moon, and stars
/// that twinkle (holding still with Reduce Motion on).
struct NightSkyBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [NightSky.midnight, NightSky.dusk, NightSky.horizon], startPoint: .top, endPoint: .bottom)
            GeometryReader { geo in
                Circle()
                    .fill(RadialGradient(colors: [NightSky.moon, NightSky.moon.opacity(0.85)], center: .topLeading, startRadius: 2, endRadius: 40))
                    .frame(width: 36, height: 36)
                    .shadow(color: NightSky.moon.opacity(0.6), radius: 20)
                    .opacity(0.9)
                    // Clear of the toolbar and the score: between them and the board.
                    .position(x: geo.size.width - 44, y: geo.size.height * 0.27)
            }
            // They twinkle slowly, so it doesn't take many.
            Ambient(rate: 8) { time in
                Canvas { gc, size in
                    drawStars(gc, size: size, t: time)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// Stars from a fixed seed, so the sky's the same every visit; more and
    /// brighter higher up.
    private func drawStars(_ gc: GraphicsContext, size: CGSize, t: Double) {
        var seed: UInt64 = 0x5EA5_0F_57A5
        func next() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 33) / Double(1 << 31)
        }
        for _ in 0..<90 {
            let x = next() * size.width
            let y = pow(next(), 1.6) * size.height
            let r = 0.4 + next() * 1.3
            let phase = next() * 6.28, speed = 0.6 + next() * 1.6
            let twinkle = 0.55 + 0.45 * sin(t * speed + phase)
            let fade = 1 - y / size.height * 0.8
            gc.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                    with: .color(NightSky.starlight.opacity(0.85 * twinkle * fade)))
        }
    }
}

extension View {
    /// The night sky, with a navigation bar to suit.
    func nightScreen(title: String) -> some View {
        background { NightSkyBackground() }
            .environment(\.colorScheme, .dark)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title).font(NightSky.font(19, italic: true)).foregroundStyle(NightSky.starlight)
                }
            }
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(.hidden, for: .navigationBar)
            .tint(NightSky.starlight)
    }

    /// A pane of dark glass.
    func nightCard(highlighted: Bool = false) -> some View {
        padding(14)
            .background(NightSky.glass.opacity(0.7), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(NightSky.starlight.opacity(highlighted ? 0.6 : 0.18), lineWidth: 1))
    }
}
