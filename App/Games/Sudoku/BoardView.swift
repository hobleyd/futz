import SwiftUI

/// A 9×9 board: digits, pencil marks, and highlights for the selected cell,
/// its row, column and box, every cell with the same digit, clashes, and
/// whatever a hint points at. Used for play and for typing a puzzle in.
struct BoardView: View {
    let cells: [SudokuCell]
    var selected: Int?
    var focusDigit: Int?
    var hintCells: Set<Int> = []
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
                GridLines(thick: false).stroke(Color.secondary.opacity(0.35), lineWidth: 0.5)
                GridLines(thick: true).stroke(Color.primary.opacity(0.8), lineWidth: 2)
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func background(_ i: Int) -> Color {
        if selected == i { return Color.accentColor.opacity(0.38) }
        if hintCells.contains(i) { return Color.orange.opacity(0.28) }
        if let d = focusDigit, cells.indices.contains(i), cells[i].value == d { return Color.accentColor.opacity(0.2) }
        if let s = selected, sees(s, i) { return Color.secondary.opacity(0.1) }
        return Color(.systemBackground)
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

private struct CellView: View {
    let cell: SudokuCell
    let background: Color
    let focusDigit: Int?
    let unit: CGFloat

    var body: some View {
        ZStack {
            background
            if cell.value != 0 {
                Text("\(cell.value)")
                    .font(.system(size: unit * 0.6, weight: cell.given ? .semibold : .regular, design: .rounded))
                    .foregroundStyle(cell.conflict ? Color.red : cell.given ? Color.primary : Color.accentColor)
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
                    .font(.system(size: third * 0.72, weight: d == focusDigit ? .bold : .regular, design: .rounded))
                    .foregroundStyle(d == focusDigit ? Color.accentColor : Color.secondary)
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
    var onDigit: (Int) -> Void
    @State private var taps = 0

    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...9, id: \.self) { d in
                let left = remaining.map { $0[d - 1] }
                Button {
                    taps += 1
                    onDigit(d)
                } label: {
                    VStack(spacing: 2) {
                        Text("\(d)")
                            .font(.system(size: notesMode ? 22 : 28, weight: notesMode ? .regular : .medium, design: .rounded))
                        if let left {
                            Text(left > 0 ? "\(left)" : "✓")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 58)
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

/// A number pad key: pressed, it shrinks a little and its background darkens.
private struct PadKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(RoundedRectangle(cornerRadius: 10))
            .background(Color.secondary.opacity(configuration.isPressed ? 0.3 : 0.12), in: RoundedRectangle(cornerRadius: 10))
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(duration: 0.18, bounce: 0.35), value: configuration.isPressed)
    }
}
