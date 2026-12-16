import SwiftUI

/// Toy Blocks' look: painted wooden toy blocks on a maple tray, on the
/// playroom table. A colour for each kind of piece.
enum ToyBox {
    /// I, O, T, S, Z, J, L, then the corner, the lines of five, three and
    /// two, the diagonal pair, the big square and the big corner.
    static let paint: [Color] = [
        Color(red: 0.25, green: 0.66, blue: 0.93), // sky blue
        Color(red: 1.00, green: 0.80, blue: 0.20), // sunflower
        Color(red: 0.62, green: 0.38, blue: 0.85), // grape
        Color(red: 0.36, green: 0.76, blue: 0.36), // apple green
        Color(red: 0.93, green: 0.30, blue: 0.27), // tomato
        Color(red: 0.22, green: 0.38, blue: 0.82), // navy
        Color(red: 1.00, green: 0.55, blue: 0.18), // tangerine
        Color(red: 0.95, green: 0.45, blue: 0.66), // rose
        Color(red: 0.13, green: 0.68, blue: 0.64), // teal
        Color(red: 0.68, green: 0.84, blue: 0.24), // lime
        Color(red: 0.47, green: 0.54, blue: 0.62), // slate
        Color(red: 0.80, green: 0.60, blue: 0.36), // bare wood
        Color(red: 0.62, green: 0.16, blue: 0.24), // cherry
        Color(red: 0.17, green: 0.46, blue: 0.30), // forest green
    ]

    static func paint(_ kind: Int) -> Color { paint[((kind % paint.count) + paint.count) % paint.count] }

    static let maple = Color(red: 0.93, green: 0.80, blue: 0.60)
    static let mapleDark = Color(red: 0.78, green: 0.60, blue: 0.40)
    static let well = Color(red: 0.70, green: 0.52, blue: 0.34)
    static let walnut = Color(red: 0.36, green: 0.22, blue: 0.13)
    static let ink = Color(red: 0.28, green: 0.17, blue: 0.10)
    static let cream = Color(red: 1.00, green: 0.97, blue: 0.90)

    static func font(_ size: CGFloat, weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// One painted wooden block: lit from the top-left, a darker edge below.
struct ToyBlock: View {
    let kind: Int
    let size: CGFloat

    var body: some View {
        let colour = ToyBox.paint(kind)
        let corner = size * 0.2
        RoundedRectangle(cornerRadius: corner)
            .fill(LinearGradient(colors: [colour.mix(with: .white, by: 0.25), colour, colour.mix(with: .black, by: 0.18)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                RoundedRectangle(cornerRadius: corner * 0.7)
                    .stroke(Color.white.opacity(0.35), lineWidth: max(1, size * 0.06))
                    .padding(size * 0.12)
            }
            .overlay(RoundedRectangle(cornerRadius: corner).stroke(colour.mix(with: .black, by: 0.35), lineWidth: max(0.5, size * 0.03)))
            .frame(width: size, height: size)
            .shadow(color: ToyBox.ink.opacity(0.3), radius: size * 0.05, y: size * 0.05)
    }
}

/// A piece: its blocks laid out at `cell` points apart.
struct ToyPiece: View {
    let shape: BlocksShape
    let cell: CGFloat
    var gap: CGFloat = 2

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(shape.cells, id: \.self) { c in
                ToyBlock(kind: shape.kind, size: cell - gap)
                    .offset(x: CGFloat(c[1]) * cell + gap / 2, y: CGFloat(c[0]) * cell + gap / 2)
            }
        }
        .frame(width: CGFloat(shape.cols) * cell, height: CGFloat(shape.rows) * cell, alignment: .topLeading)
    }
}

/// The playroom table: warm oak with a faint grain.
struct ToyTable: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.98, green: 0.93, blue: 0.84), Color(red: 0.93, green: 0.84, blue: 0.70)],
                           startPoint: .top, endPoint: .bottom)
            Canvas { gc, size in
                var seed: UInt64 = 0xB10C
                for _ in 0..<60 {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    let y = CGFloat(seed >> 40 & 0xFFFF) / 65535 * size.height
                    let wave = CGFloat(seed >> 20 & 0xFF) / 255 * 6 + 2
                    var p = Path()
                    p.move(to: CGPoint(x: 0, y: y))
                    p.addCurve(to: CGPoint(x: size.width, y: y + wave),
                               control1: CGPoint(x: size.width * 0.3, y: y - wave), control2: CGPoint(x: size.width * 0.7, y: y + wave * 2))
                    gc.stroke(p, with: .color(ToyBox.mapleDark.opacity(0.12)), lineWidth: 1)
                }
            }
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// The playroom: light, on the table, with a navigation bar to suit.
    func toyScreen(title: String) -> some View {
        background { ToyTable() }
            .environment(\.colorScheme, .light)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title).font(ToyBox.font(19)).foregroundStyle(ToyBox.ink)
                }
            }
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(.hidden, for: .navigationBar)
            .tint(ToyBox.paint(4))
    }

    /// A maple card with a soft shadow.
    func toyCard(highlighted: Bool = false) -> some View {
        padding(14)
            .background(ToyBox.cream, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(highlighted ? ToyBox.paint(6) : ToyBox.mapleDark.opacity(0.4),
                                                              lineWidth: highlighted ? 2 : 1))
            .shadow(color: ToyBox.ink.opacity(0.12), radius: 4, y: 2)
    }
}
