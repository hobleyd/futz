import PhotosUI
import SwiftUI
import UIKit

/// Typing, pasting or photographing a puzzle from elsewhere, to see which
/// rules it needs and to play it here with hints.
struct EnterPuzzleView: View {
    @Bindable var store: SudokuStore
    @Bindable var navigator: Navigator
    @State private var values = [Int](repeating: 0, count: 81)
    @State private var selected: Int? = 0
    @State private var grade: SudokuGrade?
    @State private var gradeError: String?
    @State private var confirmReplace = false
    @State private var showCamera = false
    @State private var photoItem: PhotosPickerItem?
    @State private var scanning = false
    /// What the last scan read, shown under the board to check it against.
    @State private var scan: PuzzleScanner.Result?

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
                    scanMenu
                    Spacer()
                    Button("Clear All", systemImage: "trash", role: .destructive) {
                        values = Array(repeating: 0, count: 81)
                        grade = nil
                        gradeError = nil
                        scan = nil
                    }
                }
                .labelStyle(StackedLabelStyle())
                .font(.subheadline)
                .padding(.horizontal)

                result
                    .padding(.horizontal)

                if let scan {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(scan.foundGrid ? "Your photo" : "Your photo (no grid found, so the whole photo was read)")
                            .font(.footnote).foregroundStyle(.secondary)
                        Image(uiImage: scan.grid)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.vertical)
            .comfortableWidth(620)
        }
        .navigationTitle("Your Puzzle")
        .navigationBarTitleDisplayMode(.inline)
        .blackboardScreen()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Grade") { Task { await runGrade() } }
                    .disabled(clues < 17)
            }
        }
        .overlay {
            if scanning {
                ProgressView("Reading the puzzle…")
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            DocumentCamera { image in
                showCamera = false
                Task { await read(image) }
            } onCancel: {
                showCamera = false
            }
            .ignoresSafeArea()
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            photoItem = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data)
                else {
                    gradeError = "Couldn't open that photo."
                    return
                }
                await read(image)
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
                    Text("Needs \(rule.name)").font(Chalk.font(22, weight: .bold)).foregroundStyle(Chalk.yellow)
                    Text("\(rule.tierName) · \(grade.clues) clues").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text("Beyond these rules").font(Chalk.font(22, weight: .bold)).foregroundStyle(Chalk.yellow)
                    Text("The rules get part of the way; the rest takes longer chains of reasoning or trial and error.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                if !grade.uses.isEmpty {
                    FlowUses(uses: grade.uses)
                }
                Button("Play It") {
                    if store.inProgress != nil { confirmReplace = true } else { Task { await play() } }
                }
                .buttonStyle(ChalkButtonStyle())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if let scan {
            Text(scanSummary(scan))
                .font(.footnote)
                .foregroundStyle(.secondary)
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

    private var scanMenu: some View {
        Menu {
            if DocumentCamera.isAvailable {
                Button("Take Photo", systemImage: "camera") { showCamera = true }
            }
            PhotosPicker(selection: $photoItem, matching: .images) {
                Label("Choose Photo", systemImage: "photo")
            }
        } label: {
            Label("Scan", systemImage: "camera.viewfinder")
        }
        .disabled(scanning)
    }

    /// Fills the board with what the photo reads as, for the person to check.
    private func read(_ image: UIImage) async {
        scanning = true
        defer { scanning = false }
        do {
            let result = try await PuzzleScanner.scan(image)
            values = result.values
            scan = result
            grade = nil
            gradeError = result.clues == 0 ? "No digits found. Try again closer, square on, in good light." : nil
            selected = values.firstIndex(of: 0) ?? 0
        } catch {
            gradeError = error.localizedDescription
        }
    }

    private func scanSummary(_ scan: PuzzleScanner.Result) -> String {
        let read = "Read \(scan.clues) digits from the photo."
        let check = " Check them against the photo below: tap a cell and a digit to fix it, tap the same digit again to clear it."
        let more = clues < 17 ? " A puzzle needs at least 17 clues." : " Then tap Grade."
        return read + check + more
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

/// Icon over title, so four buttons fit across a phone.
private struct StackedLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 4) {
            configuration.icon.font(.title3).frame(height: 28)
            configuration.title.font(.caption)
        }
    }
}
