import SwiftUI

/// Arrows' look: a drawing office. A cube on blueprint paper, its arrows
/// ruled in coloured inks; a miss gets the red pencil.
enum DrawingOffice {
    static let paper = Color(red: 0.07, green: 0.20, blue: 0.42)
    static let shade = Color(red: 0.04, green: 0.12, blue: 0.29)
    static let face = Color(red: 0.13, green: 0.33, blue: 0.63)
    static let line = Color(red: 0.87, green: 0.94, blue: 1.00)
    static let faint = Color(red: 0.66, green: 0.79, blue: 0.95)
    static let redPencil = Color(red: 1.00, green: 0.30, blue: 0.27)
    static let highlighter = Color(red: 1.00, green: 0.88, blue: 0.35)

    /// Only to tell neighbours apart (the engine picks, from as many as there
    /// are here): an arrow's colour means nothing. (No
    /// reds: that's a miss.)
    static let inks: [Color] = [
        .white,
        Color(red: 1.00, green: 0.88, blue: 0.40),
        Color(red: 0.49, green: 0.93, blue: 0.96),
        Color(red: 0.62, green: 0.95, blue: 0.62),
        Color(red: 1.00, green: 0.73, blue: 0.45),
        Color(red: 0.84, green: 0.74, blue: 1.00),
    ]

    static func ink(_ n: Int) -> Color { inks[n % inks.count] }

    static func font(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

/// Blueprint paper: fine squares, with every fifth line heavier.
private struct BlueprintBackground: View {
    var body: some View {
        Canvas { gc, size in
            gc.fill(Path(CGRect(origin: .zero, size: size)),
                    with: .linearGradient(Gradient(colors: [DrawingOffice.paper, DrawingOffice.shade]),
                                          startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
            let step: CGFloat = 16
            for heavy in [false, true] {
                var lines = Path()
                for i in 0...Int(max(size.width, size.height) / step) where (i % 5 == 0) == heavy {
                    let at = CGFloat(i) * step
                    lines.move(to: CGPoint(x: at, y: 0))
                    lines.addLine(to: CGPoint(x: at, y: size.height))
                    lines.move(to: CGPoint(x: 0, y: at))
                    lines.addLine(to: CGPoint(x: size.width, y: at))
                }
                gc.stroke(lines, with: .color(DrawingOffice.line.opacity(heavy ? 0.10 : 0.045)), lineWidth: 1)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

extension View {
    /// Blueprint paper, with a navigation bar to suit.
    func blueprintScreen(title: String) -> some View {
        background { BlueprintBackground() }
            .foregroundStyle(DrawingOffice.line)
            .environment(\.colorScheme, .dark)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title).font(DrawingOffice.font(17)).foregroundStyle(DrawingOffice.line)
                }
            }
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(.hidden, for: .navigationBar)
            .tint(DrawingOffice.line)
    }

    /// A panel ruled on the drawing.
    func blueprintCard(highlighted: Bool = false) -> some View {
        padding(14)
            .background(DrawingOffice.shade.opacity(0.75), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(DrawingOffice.line.opacity(highlighted ? 0.8 : 0.3), lineWidth: 1))
    }
}
