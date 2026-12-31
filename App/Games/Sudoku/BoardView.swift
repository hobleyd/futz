import SwiftUI

/// A 9×9 board: digits, pencil marks, and highlights for the selected cell,
/// its row, column and box, every cell with the same digit, clashes, and
/// whatever a hint points at. Used for play and for typing a puzzle in.
struct BoardView: View {
    let cells: [SudokuCell]
    var selected: Int?
    var focusDigit: Int?
    var hintCells: Set<Int> = []
    var blast: NoteBlast?
    var onTap: (Int) -> Void

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let unit = side / 9
            ZStack(alignment: .topLeading) {
                ForEach(0..<81, id: \.self) { i in
                    CellView(cell: cells.indices.contains(i) ? cells[i] : .empty,
                             background: background(i),
                             focusDigit: focusDigit,
                             unit: unit)
                        .frame(width: unit, height: unit)
                        .contentShape(Rectangle())
                        .onTapGesture { onTap(i) }
                        .offset(x: CGFloat(i % 9) * unit, y: CGFloat(i / 9) * unit)
                        .accessibilityElement()
                        .accessibilityLabel(label(i))
                        .accessibilityAddTraits(selected == i ? [.isButton, .isSelected] : .isButton)
                }
                Color.clear.chalkStroke(ChalkGridLines(thick: false), color: Chalk.white.opacity(0.45), width: 0.6)
                Color.clear.chalkStroke(ChalkGridLines(thick: true), width: 2.2)
                if let blast {
                    BlastView(digit: blast.digit, size: unit / 3)
                        .position(x: (CGFloat(blast.cell % 9) + (CGFloat((blast.digit - 1) % 3) + 0.5) / 3) * unit,
                                  y: (CGFloat(blast.cell / 9) + (CGFloat((blast.digit - 1) / 3) + 0.5) / 3) * unit)
                        .id(blast.id)
                }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func background(_ i: Int) -> Color {
        if selected == i { return Chalk.yellow.opacity(0.3) }
        if hintCells.contains(i) { return Chalk.orange.opacity(0.3) }
        if let d = focusDigit, cells.indices.contains(i), cells[i].value == d { return Chalk.blue.opacity(0.2) }
        if let s = selected, sees(s, i) { return Chalk.white.opacity(0.07) }
        return .clear
    }

    private func sees(_ a: Int, _ b: Int) -> Bool {
        a / 9 == b / 9 || a % 9 == b % 9 || (a / 27 == b / 27 && (a % 9) / 3 == (b % 9) / 3)
    }

    private func label(_ i: Int) -> String {
        let place = "Row \(i / 9 + 1), column \(i % 9 + 1)"
        guard cells.indices.contains(i) else { return place }
        let c = cells[i]
        if c.value != 0 { return "\(place), \(c.value)\(c.given ? ", given" : "")\(c.conflict ? ", clashes" : "")" }
        if !c.notes.isEmpty { return "\(place), notes \(c.notes.map(String.init).joined(separator: " "))" }
        return "\(place), empty"
    }
}

/// A note that clashed: it's written, swells and reddens, then bursts into
/// bits of chalk. With Reduce Motion on, it only fades.
private struct BlastView: View {
    let digit: Int
    /// A note's width.
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var swollen = false
    @State private var burst = false
    /// The digit's gone almost at once: it's the bits that fly.
    @State private var gone = false
    @State private var faded = false

    var body: some View {
        ZStack {
            if !reduceMotion {
                Circle()
                    .stroke(Chalk.orange, lineWidth: 2)
                    .frame(width: size, height: size)
                    .scaleEffect(burst ? 4 : 0.4)
                    .opacity(burst ? 0 : swollen ? 0.6 : 0)
                ForEach(0..<14, id: \.self) { i in
                    let angle = Double(i) / 14 * 2 * .pi + (i % 2 == 0 ? 0.15 : -0.1)
                    let reach = size * [3.2, 1.7, 2.5][i % 3]
                    RoundedRectangle(cornerRadius: 1)
                        .fill([Chalk.red, Chalk.yellow, Chalk.white][i % 3])
                        .frame(width: size * 0.42, height: size * 0.24)
                        .rotationEffect(.radians(burst ? angle + 4 : angle))
                        .scaleEffect(burst ? 0.5 : 1)
                        .offset(x: burst ? cos(angle) * reach : 0, y: burst ? sin(angle) * reach : 0)
                        .opacity(faded ? 0 : swollen ? 1 : 0)
                }
            }
            Text("\(digit)")
                .font(Chalk.font(size * 0.74, weight: .bold))
                .foregroundStyle(swollen || reduceMotion ? Chalk.red : Chalk.white)
                .scaleEffect(reduceMotion ? 1 : gone ? 2.6 : swollen ? 1.8 : 1)
                .opacity(gone ? 0 : 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(.easeIn(duration: 0.22)) { swollen = true }
            withAnimation(.easeOut(duration: 0.65).delay(0.22)) { burst = true }
            withAnimation(.easeIn(duration: 0.65).delay(0.22)) { faded = true }
            withAnimation(.easeOut(duration: 0.15).delay(reduceMotion ? 0.7 : 0.22)) { gone = true }
        }
    }
}

private struct CellView: View {
    let cell: SudokuCell
    let background: Color
    let focusDigit: Int?
    let unit: CGFloat

    var body: some View {
        ZStack {
            background
            if cell.value != 0 {
                // Givens in white chalk; yours in blue.
                Text("\(cell.value)")
                    .font(Chalk.font(unit * 0.62, weight: cell.given ? .bold : .regular))
                    .foregroundStyle(cell.conflict ? Chalk.red : cell.given ? Chalk.white : Chalk.blue)
            } else if !cell.notes.isEmpty {
                notes
            }
        }
    }

    private var notes: some View {
        let third = unit / 3
        return ZStack(alignment: .topLeading) {
            ForEach(cell.notes, id: \.self) { d in
                Text("\(d)")
                    .font(Chalk.font(third * 0.74, weight: d == focusDigit ? .bold : .light))
                    .foregroundStyle(d == focusDigit ? Chalk.yellow : Chalk.white.opacity(0.6))
                    .frame(width: third, height: third)
                    .offset(x: CGFloat((d - 1) % 3) * third, y: CGFloat((d - 1) / 3) * third)
            }
        }
        .frame(width: unit, height: unit, alignment: .topLeading)
    }
}

/// The board's lines: every cell's when `thick` is false, the boxes' and the
/// border when true.
struct GridLines: Shape {
    let thick: Bool

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let unit = rect.width / 9
        for i in 0...9 where (i % 3 == 0) == thick {
            let x = CGFloat(i) * unit
            p.move(to: CGPoint(x: x, y: 0))
            p.addLine(to: CGPoint(x: x, y: rect.height))
            p.move(to: CGPoint(x: 0, y: x))
            p.addLine(to: CGPoint(x: rect.width, y: x))
        }
        return p
    }
}

/// Digits 1–9 in a row, each showing how many are left to place. A key
/// sinks and darkens while it's held, with a tap you can feel.
struct NumberPad: View {
    var remaining: [Int]?
    var notesMode = false
    /// Three rows of three, rather than one of nine.
    var square = false
    var onDigit: (Int) -> Void
    @State private var taps = 0

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: square ? 3 : 9), spacing: 6) {
            ForEach(1...9, id: \.self) { d in
                let left = remaining.map { $0[d - 1] }
                Button {
                    taps += 1
                    onDigit(d)
                } label: {
                    VStack(spacing: 2) {
                        Text("\(d)")
                            .font(Chalk.font(notesMode ? 21 : 28, weight: notesMode ? .light : .bold))
                            .foregroundStyle(notesMode ? Chalk.yellow : Chalk.white)
                        if let left {
                            Text(left > 0 ? "\(left)" : "✓")
                                .font(Chalk.font(11, weight: .light))
                                .foregroundStyle(Chalk.white.opacity(0.6))
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: square ? 76 : 58)
                }
                .buttonStyle(PadKeyStyle())
                .opacity(left == 0 ? 0.35 : 1)
                .accessibilityLabel(notesMode ? "Note \(d)" : "\(d)")
                .accessibilityValue(left.map { "\($0) left" } ?? "")
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
    }
}

/// A number pad key, chalked on the board: pressed, it shrinks a little and
/// brightens, as if rubbed.
private struct PadKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(RoundedRectangle(cornerRadius: 10))
            .background(Chalk.white.opacity(configuration.isPressed ? 0.22 : 0.07), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Chalk.white.opacity(0.28), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(duration: 0.18, bounce: 0.35), value: configuration.isPressed)
    }
}
