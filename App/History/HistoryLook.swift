import SwiftUI

/// A game's own colours and lettering, for its past results.
struct HistoryLook {
    let ink: Color
    /// The games before, and small print.
    let faint: Color
    /// The latest.
    let accent: Color
    /// What's behind the graph, near enough.
    let ground: Color
    let font: (CGFloat) -> Font
}

extension PastGame {
    var look: HistoryLook {
        switch self {
        case .sudoku:
            HistoryLook(ink: Chalk.white, faint: Chalk.white.opacity(0.65), accent: Chalk.yellow, ground: Chalk.slate) { Chalk.font($0, weight: .bold) }
        case .anagram:
            HistoryLook(ink: Library.ink, faint: Library.faded, accent: Library.stamp, ground: Library.paper) { Library.serif($0, bold: true) }
        case .lab:
            HistoryLook(ink: .white, faint: .white.opacity(0.6), accent: .labGlow, ground: Color(red: 0.02, green: 0.04, blue: 0.03)) { .system(size: $0, weight: .semibold) }
        case .blocks:
            HistoryLook(ink: ToyBox.ink, faint: ToyBox.ink.opacity(0.65), accent: ToyBox.paint(4), ground: ToyBox.cream) { ToyBox.font($0) }
        case .hexes:
            HistoryLook(ink: NightSky.starlight, faint: NightSky.mist, accent: NightSky.moon, ground: NightSky.glass) { NightSky.font($0) }
        case .bus:
            HistoryLook(ink: Street.ink, faint: Street.ink.opacity(0.65), accent: Livery.of(0).color, ground: Street.card) { Street.font($0) }
        case .arrows:
            HistoryLook(ink: DrawingOffice.line, faint: DrawingOffice.faint, accent: DrawingOffice.highlighter, ground: DrawingOffice.shade) { DrawingOffice.font($0) }
        }
    }
}

extension View {
    /// The game's own background and navigation bar.
    @ViewBuilder
    func historyScreen(_ game: PastGame, title: String) -> some View {
        switch game {
        case .sudoku:
            historyTitle(title, font: Chalk.font(20, weight: .bold), ink: Chalk.white).blackboardScreen()
        case .anagram:
            historyTitle(title, font: Library.serif(19, bold: true), ink: Library.ink).libraryScreen()
        case .lab:
            historyTitle(title, font: .chalk(19), ink: .labGlow)
                .background { LabBackground() }
                .environment(\.colorScheme, .dark)
                .toolbarColorScheme(.dark, for: .navigationBar)
                .toolbarBackground(.hidden, for: .navigationBar)
                .tint(.labGlow)
        case .blocks: toyScreen(title: title)
        case .hexes: nightScreen(title: title)
        case .bus: streetScreen(title: title)
        case .arrows: blueprintScreen(title: title)
        }
    }

    private func historyTitle(_ title: String, font: Font, ink: Color) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title).font(font).foregroundStyle(ink)
                }
            }
    }

    /// The game's own card.
    @ViewBuilder
    func historyCard(_ game: PastGame) -> some View {
        switch game {
        case .anagram: padding(14).libraryCard()
        case .blocks: toyCard()
        case .hexes: nightCard()
        case .bus: streetCard()
        case .arrows: blueprintCard()
        case .sudoku: historyPane(Chalk.white.opacity(0.06), edge: .clear)
        case .lab: historyPane(.black.opacity(0.45), edge: .labGlow.opacity(0.18))
        }
    }

    /// A card to read a graph on: as the game's own, unless what's behind that
    /// would show through.
    @ViewBuilder
    func historyPage(_ game: PastGame) -> some View {
        switch game {
        case .sudoku: historyPane(Chalk.slate.opacity(0.94), edge: Chalk.white.opacity(0.15))
        case .hexes: historyPane(NightSky.glass.opacity(0.96), edge: NightSky.starlight.opacity(0.18))
        default: historyCard(game)
        }
    }

    private func historyPane(_ fill: Color, edge: Color) -> some View {
        padding(14)
            .background(fill, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(edge, lineWidth: 1))
    }
}
