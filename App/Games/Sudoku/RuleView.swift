import SwiftUI

/// One rule explained: what to look for, a worked example on a board, and
/// how it works. Pushed from the rule list; shown in a sheet during play
/// (`RuleSheet`).
struct RuleView: View {
    let rule: RuleInfo
    let service: SudokuService
    @State private var example: RuleExample?
    @State private var failed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(rule.tierName.uppercased())
                        .font(Chalk.font(13, weight: .bold))
                        .tracking(1.5)
                        .foregroundStyle(Chalk.yellow)
                    Text(rule.summary)
                        .font(Chalk.font(21, weight: .bold))
                        .foregroundStyle(Chalk.white)
                        .fixedSize(horizontal: false, vertical: true)
                }

                illustration

                VStack(alignment: .leading, spacing: 6) {
                    Text("How it works").font(Chalk.font(18, weight: .bold)).foregroundStyle(Chalk.yellow)
                    Text(rule.explanation)
                        .font(Chalk.font(16))
                        .foregroundStyle(Chalk.white.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .comfortableWidth(620)
        }
        .navigationTitle(rule.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(rule.name).font(Chalk.font(18, weight: .bold)).foregroundStyle(Chalk.white)
            }
        }
        .blackboardScreen()
        .task(id: rule.id) {
            do {
                example = try await service.example(rule: rule.id)
            } catch {
                failed = true
            }
        }
    }

    @ViewBuilder
    private var illustration: some View {
        if let example {
            VStack(alignment: .leading, spacing: 10) {
                ExampleBoard(example: example)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Example board")
                    .accessibilityValue(example.caption)
                ExampleLegend(step: example.step)
                Text(example.caption)
                    .font(Chalk.font(15, weight: .light))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
        } else if !failed {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { ProgressView() }
        }
    }
}

/// `RuleView` in a sheet of its own, for looking a rule up mid-puzzle
/// without leaving it.
struct RuleSheet: View {
    let rule: RuleInfo
    let service: SudokuService
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            RuleView(rule: rule, service: service)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
        }
    }
}

/// The example's board: the houses the rule looks in shaded, the pattern's
/// cells in orange, digits it places in green, and candidates it crosses off
/// struck through in red. Givens of the digit the pattern is about are tinted
/// too, as they're often why it can only go where it does.
private struct ExampleBoard: View {
    let example: RuleExample

    private var step: RuleExample.Step { example.step }
    private var pattern: Set<Int> { Set(step.cells) }
    private var placed: [Int: Int] {
        Dictionary(step.placements.map { ($0[0], $0[1]) }, uniquingKeysWith: { a, _ in a })
    }
    private var crossed: Set<[Int]> { Set(step.eliminations) }
    private var houseCells: Set<Int> {
        Set(step.houses.flatMap(cells(of:)))
    }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let unit = side / 9
            ZStack(alignment: .topLeading) {
                ForEach(0..<81, id: \.self) { i in
                    cell(i, unit: unit)
                        .frame(width: unit, height: unit)
                        .offset(x: CGFloat(i % 9) * unit, y: CGFloat(i / 9) * unit)
                }
                Color.clear.chalkStroke(ChalkGridLines(thick: false), color: Chalk.white.opacity(0.45), width: 0.6)
                Color.clear.chalkStroke(ChalkGridLines(thick: true), width: 2.2)
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func cell(_ i: Int, unit: CGFloat) -> some View {
        let c = example.cells.indices.contains(i) ? example.cells[i] : .empty
        return ZStack {
            background(i, c)
            if let d = placed[i] {
                Text("\(d)")
                    .font(Chalk.font(unit * 0.62, weight: .bold))
                    .foregroundStyle(Chalk.green)
            } else if c.value != 0 {
                Text("\(c.value)")
                    .font(Chalk.font(unit * 0.62, weight: .bold))
                    .foregroundStyle(Chalk.white)
            } else if !c.notes.isEmpty {
                notes(i, c.notes, unit: unit)
            }
        }
    }

    private func background(_ i: Int, _ c: SudokuCell) -> Color {
        if pattern.contains(i) || placed[i] != nil { return Chalk.orange.opacity(0.3) }
        if step.eliminations.contains(where: { $0[0] == i }) { return Chalk.red.opacity(0.14) }
        if c.value != 0, step.digits.contains(c.value) { return Chalk.blue.opacity(0.22) }
        if houseCells.contains(i) { return Chalk.white.opacity(0.08) }
        return .clear
    }

    private func notes(_ i: Int, _ notes: [Int], unit: CGFloat) -> some View {
        let third = unit / 3
        return ZStack(alignment: .topLeading) {
            ForEach(notes, id: \.self) { d in
                let isCrossed = crossed.contains([i, d])
                let isKey = pattern.contains(i) && step.digits.contains(d)
                Text("\(d)")
                    .font(Chalk.font(third * 0.78, weight: isCrossed || isKey ? .bold : .light))
                    .strikethrough(isCrossed, color: Chalk.red)
                    .foregroundStyle(isCrossed ? Chalk.red : isKey ? Chalk.yellow : Chalk.white.opacity(0.6))
                    .frame(width: third, height: third)
                    .offset(x: CGFloat((d - 1) % 3) * third, y: CGFloat((d - 1) / 3) * third)
            }
        }
        .frame(width: unit, height: unit, alignment: .topLeading)
    }

    /// The cells of house `h`: rows 0–8, columns 9–17, boxes 18–26.
    private func cells(of h: Int) -> [Int] {
        switch h {
        case 0..<9: return (0..<9).map { h * 9 + $0 }
        case 9..<18: return (0..<9).map { $0 * 9 + (h - 9) }
        default:
            let b = h - 18
            let (r0, c0) = ((b / 3) * 3, (b % 3) * 3)
            return (0..<9).map { (r0 + $0 / 3) * 9 + c0 + $0 % 3 }
        }
    }
}

/// What the board's marks mean, listing only those the example uses.
private struct ExampleLegend: View {
    let step: RuleExample.Step

    var body: some View {
        HStack(spacing: 14) {
            item { RoundedRectangle(cornerRadius: 3).fill(Chalk.orange.opacity(0.3)) } text: { "The pattern" }
            if !step.placements.isEmpty {
                item { Text("4").font(Chalk.font(13, weight: .bold)).foregroundStyle(Chalk.green) } text: { "Goes here" }
            }
            if !step.eliminations.isEmpty {
                item { Text("4").font(Chalk.font(13, weight: .bold)).strikethrough(color: Chalk.red).foregroundStyle(Chalk.red) } text: { "Crossed off" }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }

    private func item(@ViewBuilder _ mark: () -> some View, text: () -> String) -> some View {
        HStack(spacing: 5) {
            mark().frame(width: 14, height: 14)
            Text(text())
        }
    }
}
