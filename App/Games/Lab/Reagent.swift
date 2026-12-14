import SwiftUI

/// The lab's reagents: a colour, a name and a symbol each, so they can be
/// told apart without telling colours apart. The engine numbers them 0–13.
struct Reagent {
    let name: String
    let symbol: String
    let red, green, blue: Double

    init(name: String, color: (Double, Double, Double), symbol: String) {
        self.name = name
        self.symbol = symbol
        (red, green, blue) = color
    }

    var color: Color { Color(red: red, green: green, blue: blue) }
    /// Dark ink on a bright reagent, light on a dark one.
    var ink: Color {
        0.299 * red + 0.587 * green + 0.114 * blue > 0.55 ? .black.opacity(0.42) : .white.opacity(0.62)
    }

    static let all: [Reagent] = [
        Reagent(name: "Toxic Green", color: (0.36, 0.92, 0.18), symbol: "atom"),
        Reagent(name: "Plasma Pink", color: (1.00, 0.24, 0.62), symbol: "heart.fill"),
        Reagent(name: "Cobalt", color: (0.20, 0.40, 1.00), symbol: "drop.fill"),
        Reagent(name: "Molten Orange", color: (1.00, 0.50, 0.05), symbol: "flame.fill"),
        Reagent(name: "Ultraviolet", color: (0.58, 0.24, 0.95), symbol: "sparkles"),
        Reagent(name: "Acid Yellow", color: (0.98, 0.90, 0.12), symbol: "bolt.fill"),
        Reagent(name: "Arterial Red", color: (0.82, 0.06, 0.14), symbol: "cross.fill"),
        Reagent(name: "Coolant", color: (0.10, 0.88, 0.96), symbol: "snowflake"),
        Reagent(name: "Swamp Mud", color: (0.52, 0.33, 0.12), symbol: "leaf.fill"),
        Reagent(name: "Ectoplasm", color: (0.72, 1.00, 0.84), symbol: "moon.fill"),
        Reagent(name: "Bone White", color: (0.93, 0.91, 0.86), symbol: "circle.fill"),
        Reagent(name: "Graphite", color: (0.36, 0.38, 0.46), symbol: "square.fill"),
        Reagent(name: "Salmon Serum", color: (1.00, 0.63, 0.52), symbol: "star.fill"),
        Reagent(name: "Deep Teal", color: (0.00, 0.52, 0.46), symbol: "triangle.fill"),
    ]

    static func of(_ n: Int) -> Reagent {
        all[((n % all.count) + all.count) % all.count]
    }
}

/// The lab at night: a dark bench under a green lamp, on graph paper.
struct LabBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.03, green: 0.07, blue: 0.06), Color(red: 0.02, green: 0.03, blue: 0.05)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(red: 0.2, green: 0.9, blue: 0.4).opacity(0.16), .clear],
                           center: .init(x: 0.5, y: 0.35), startRadius: 10, endRadius: 420)
            Canvas { context, size in
                let step: CGFloat = 22
                var path = Path()
                var x: CGFloat = 0
                while x < size.width {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                    x += step
                }
                var y: CGFloat = 0
                while y < size.height {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                    y += step
                }
                context.stroke(path, with: .color(Color(red: 0.4, green: 1, blue: 0.6).opacity(0.045)), lineWidth: 0.5)
            }
        }
        .ignoresSafeArea()
    }
}

extension Font {
    /// Lab notes, chalked on the board.
    static func chalk(_ size: CGFloat) -> Font { .custom("Chalkduster", size: size) }
}

extension Color {
    /// The lab's glow: the green of something that shouldn't be glowing.
    static let labGlow = Color(red: 0.45, green: 1.0, blue: 0.45)
}
