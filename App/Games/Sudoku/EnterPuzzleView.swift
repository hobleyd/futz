import SwiftUI
import UIKit

/// Typing or pasting in a puzzle from elsewhere, to see which rules it needs
/// and to play it here with hints.
struct EnterPuzzleView: View {
    @Bindable var store: SudokuStore
    @Bindable var navigator: Navigator
    @State private var values = [Int](repeating: 0, count: 81)
    @State private var selected: Int? = 0
    @State private var grade: SudokuGrade?
    @State private var gradeError: String?
    @State private var confirmReplace = false

    private var puzzle: String { values.map { $0 == 0 ? "." : String($0) }.joined() }
    private var clues: Int { values.filter { $0 != 0 }.count }

    private var cells: [SudokuCell] {
        values.enumerated().map { i, v in
            SudokuCell(value: v, given: true, notes: [], conflict: v != 0 && peers(i).contains { values[$0] == v })
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                BoardView(cells: cells, selected: selected) { selected = $0 }
                    .padding(.horizontal, 8)

                NumberPad { d in set(d) }
                    .padding(.horizontal, 8)

                HStack {
                    Button("Clear Cell", systemImage: "delete.left") { set(0) }
                    Spacer()
                    Button("Paste", systemImage: "doc.on.clipboard") { paste() }
                    Spacer()
                    Button("Clear All", systemImage: "trash", role: .destructive) {
                        values = Array(repeating: 0, count: 81)
                        grade = nil
                        gradeError = nil
                    }
                }
                .font(.subheadline)
                .padding(.horizontal)

                result
                    .padding(.horizontal)
            }
            .padding(.vertical)
        }
        .navigationTitle("Your Puzzle")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Grade") { Task { await runGrade() } }
                    .disabled(clues < 17)
            }
        }
        .confirmationDialog("Start this puzzle?", isPresented: $confirmReplace, titleVisibility: .visible) {
            Button("Start", role: .destructive) { Task { await play() } }
        } message: {
            Text("The puzzle you're part-way through will be lost.")
        }
    }

    @ViewBuilder
    private var result: some View {
        if let gradeError {
            Label(gradeError, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if let grade {
            VStack(alignment: .leading, spacing: 8) {
                if let rule = grade.technique {
                    Text("Needs \(rule.name)").font(.title3.bold())
                    Text("\(rule.tierName) · \(grade.clues) clues").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text("Beyond these rules").font(.title3.bold())
                    Text("The rules get part of the way; the rest takes longer chains of reasoning or trial and error.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                if !grade.uses.isEmpty {
                    FlowUses(uses: grade.uses)
                }
                Button("Play It") {
                    if store.inProgress != nil { confirmReplace = true } else { Task { await play() } }
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(clues < 17 ? "Tap a cell, then a digit. \(clues) clues so far; a puzzle needs at least 17."
                            : "\(clues) clues. Tap Grade to see which rules it needs.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func set(_ d: Int) {
        guard let s = selected else { return }
        values[s] = values[s] == d ? 0 : d
        grade = nil
        gradeError = nil
        if d != 0, s < 80 { selected = s + 1 }
    }

    /// Takes the first 81 digits and dots (or zeros) from the clipboard.
    private func paste() {
        let text = UIPasteboard.general.string ?? ""
        let chars = text.filter { "0123456789._".contains($0) }
        guard chars.count >= 81 else {
            gradeError = "The clipboard doesn't hold a puzzle: it needs 81 digits, with 0 or . for the empty cells."
            return
        }
        values = chars.prefix(81).map { Int(String($0)) ?? 0 }
        grade = nil
        gradeError = nil
    }

    private func runGrade() async {
        do {
            grade = try await store.service.grade(puzzle: puzzle)
            gradeError = nil
        } catch {
            grade = nil
            gradeError = error.localizedDescription
        }
    }

    private func play() async {
        if await store.enter(puzzle: puzzle) {
            navigator.path = [.sudoku, .sudokuGame]
        }
    }

    private func peers(_ i: Int) -> [Int] {
        (0..<81).filter { o in
            o != i && (o / 9 == i / 9 || o % 9 == i % 9 || (o / 27 == i / 27 && (o % 9) / 3 == (i % 9) / 3))
        }
    }
}
