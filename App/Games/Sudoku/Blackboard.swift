import SwiftUI

/// Sudoku's look: a professor's blackboard. Slate, chalk in a few colours,
/// famous equations half rubbed out behind the work, and hints on sticky notes.
enum Chalk {
    static let slate = Color(red: 0.13, green: 0.19, blue: 0.17)
    static let deepSlate = Color(red: 0.08, green: 0.12, blue: 0.11)
    static let white = Color(red: 0.95, green: 0.94, blue: 0.89)
    static let yellow = Color(red: 0.98, green: 0.88, blue: 0.45)
    static let blue = Color(red: 0.58, green: 0.82, blue: 0.99)
    static let pink = Color(red: 0.98, green: 0.62, blue: 0.72)
    static let orange = Color(red: 0.99, green: 0.70, blue: 0.40)
    static let green = Color(red: 0.62, green: 0.93, blue: 0.62)
    static let red = Color(red: 1.00, green: 0.47, blue: 0.45)

    static func font(_ size: CGFloat, weight: Weight = .regular) -> Font {
        .custom(weight.name, size: size)
    }

    enum Weight {
        case light, regular, bold
        var name: String {
            switch self {
            case .light: "ChalkboardSE-Light"
            case .regular: "ChalkboardSE-Regular"
            case .bold: "ChalkboardSE-Bold"
            }
        }
    }

    /// Handwriting in pen, for sticky notes.
    static func pen(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "Noteworthy-Bold" : "Noteworthy-Light", size: size)
    }

    static let ink = Color(red: 0.13, green: 0.14, blue: 0.22)
    static let note = Color(red: 0.99, green: 0.91, blue: 0.47)
    static let pinkNote = Color(red: 0.99, green: 0.74, blue: 0.80)
}

/// The blackboard: slate, smudges of old chalk, and the great equations of
/// whoever lectured here last, nearly rubbed out.
struct BlackboardBackground: View {
    private static let scribbles: [(String, CGFloat, CGFloat, Double, CGFloat)] = [
        ("E = mc²", 0.70, 0.10, -6, 30),
        ("e^iπ + 1 = 0", 0.20, 0.22, 4, 22),
        ("∇ · E = ρ / ε₀", 0.78, 0.36, -3, 20),
        ("Σ 1/n² = π²/6", 0.18, 0.50, 7, 22),
        ("a² + b² = c²", 0.74, 0.62, -8, 24),
        ("∫ e^−x² dx = √π", 0.26, 0.76, 3, 20),
        ("Gμν + Λgμν = 8πG Tμν", 0.60, 0.88, -2, 17),
        ("iħ ∂ψ/∂t = Ĥψ", 0.30, 0.95, 5, 19),
        ("1 + 2 + … + 9 = 45", 0.55, 0.04, 2, 17),
    ]

    var body: some View {
        GeometryReader { geo in
            ZStack {
                LinearGradient(colors: [Chalk.slate, Chalk.deepSlate], startPoint: .top, endPoint: .bottom)
                // Where the eraser's been.
                ForEach(0..<4, id: \.self) { i in
                    Ellipse()
                        .fill(Chalk.white.opacity(0.035))
                        .frame(width: geo.size.width * 0.8, height: 90)
                        .rotationEffect(.degrees(Double(i) * 9 - 12))
                        .position(x: geo.size.width * (0.3 + 0.15 * CGFloat(i)), y: geo.size.height * (0.18 + 0.22 * CGFloat(i)))
                        .blur(radius: 18)
                }
                ForEach(Self.scribbles.indices, id: \.self) { i in
                    let s = Self.scribbles[i]
                    Text(s.0)
                        .font(Chalk.font(s.4, weight: .light))
                        .foregroundStyle(Chalk.white.opacity(0.075))
                        .fixedSize()
                        .rotationEffect(.degrees(s.3))
                        .position(x: geo.size.width * s.1, y: geo.size.height * s.2)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

extension View {
    /// A blackboard behind the screen, chalk-coloured text and a bar to suit.
    func blackboardScreen() -> some View {
        background { BlackboardBackground() }
            .environment(\.colorScheme, .dark)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(.hidden, for: .navigationBar)
            .tint(Chalk.yellow)
    }

    /// A line drawn in chalk: solid, with a grainy halo.
    func chalkStroke<S: Shape>(_ shape: S, color: Color = Chalk.white, width: CGFloat) -> some View {
        overlay {
            ZStack {
                shape.stroke(color.opacity(0.85), style: StrokeStyle(lineWidth: width, lineCap: .round))
                shape.stroke(color.opacity(0.25), style: StrokeStyle(lineWidth: width * 2.2, lineCap: .round, dash: [0.8, 1.7]))
            }
            .allowsHitTesting(false)
        }
    }
}

/// The board's lines as drawn by hand: each wobbles a little, the same way
/// every time.
struct ChalkGridLines: Shape {
    let thick: Bool

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let unit = rect.width / 9
        for i in 0...9 where (i % 3 == 0) == thick {
            let at = CGFloat(i) * unit
            let wobble = thick ? 1.6 : 0.8
            let a = wobble * sin(Double(i) * 2.3 + 0.7)
            let b = wobble * cos(Double(i) * 1.7 + 0.2)
            // Down, then across, each through a slightly-off middle.
            p.move(to: CGPoint(x: at + a, y: -1))
            p.addQuadCurve(to: CGPoint(x: at - b, y: rect.height + 1), control: CGPoint(x: at + b * 1.5, y: rect.height / 2))
            p.move(to: CGPoint(x: -1, y: at - a))
            p.addQuadCurve(to: CGPoint(x: rect.width + 1, y: at + b), control: CGPoint(x: rect.width / 2, y: at - b * 1.5))
        }
        return p
    }
}

/// Chalk on slate, outlined, for buttons.
struct ChalkButtonStyle: ButtonStyle {
    var prominent = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Chalk.font(17, weight: .bold))
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .foregroundStyle(prominent ? Chalk.deepSlate : Chalk.white)
            .background(prominent ? Chalk.yellow.opacity(0.9) : Chalk.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(prominent ? Color.clear : Chalk.white.opacity(0.5), lineWidth: 1.2))
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(duration: 0.18), value: configuration.isPressed)
    }
}

/// A sticky note, taped to the board.
struct StickyNote<Content: View>: View {
    var color = Chalk.note
    var tilt: Double = -1.2
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(color, in: Rectangle())
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [.clear, .black.opacity(0.08)], startPoint: .top, endPoint: .bottom).frame(height: 18)
            }
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Color.white.opacity(0.45))
                    .frame(width: 70, height: 18)
                    .rotationEffect(.degrees(-3))
                    .offset(y: -9)
            }
            .foregroundStyle(Chalk.ink)
            .environment(\.colorScheme, .light)
            .rotationEffect(.degrees(tilt))
            .shadow(color: .black.opacity(0.45), radius: 5, x: 1, y: 4)
    }
}

/// The ledge under the board: chalk, and the eraser.
struct ChalkTray: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 2)
                .fill(LinearGradient(colors: [Color(red: 0.55, green: 0.38, blue: 0.22), Color(red: 0.35, green: 0.22, blue: 0.12)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(height: 9)
                .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
            HStack(spacing: 10) {
                Spacer()
                Capsule().fill(Chalk.white).frame(width: 34, height: 6)
                Capsule().fill(Chalk.yellow).frame(width: 22, height: 6).rotationEffect(.degrees(-4))
                Capsule().fill(Chalk.blue).frame(width: 28, height: 6).rotationEffect(.degrees(3))
                Spacer().frame(width: 40)
                // The eraser: felt under wood.
                VStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 2).fill(Color(red: 0.62, green: 0.45, blue: 0.28)).frame(width: 46, height: 7)
                    Rectangle().fill(Color(red: 0.30, green: 0.30, blue: 0.32)).frame(width: 46, height: 5)
                }
                Spacer()
            }
            .offset(y: -7)
        }
        .frame(height: 20)
        .accessibilityHidden(true)
    }
}
