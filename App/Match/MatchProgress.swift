import Foundation

/// How far a player's got, sent to the other phone after every move, for
/// the race lanes in the match bar.
struct MatchProgress: Codable, Equatable, Sendable {
    /// How far through, from 0 to 1, for a game with a finish line.
    var fraction: Double?
    /// The score, for a game scored by points.
    var score: Int?
    /// A few words on it ("52 of 64 filled").
    var text: String

    /// The squares filled in (without a clash) of those that started empty.
    static func sudoku(_ game: SudokuGame) -> MatchProgress {
        let open = max(1, game.cells.filter { !$0.given }.count)
        let filled = game.cells.filter { !$0.given && $0.value != 0 && !$0.conflict }.count
        return MatchProgress(fraction: game.solved ? 1 : Double(filled) / Double(open), text: "\(filled) of \(open) filled")
    }

    /// The layers sorted: each reagent's longest run from the bottom of a
    /// flask, as a share of all the layers. A layer of each reagent at the
    /// bottom of some flask is where a rack starts, so that counts as none.
    static func lab(_ game: LabGame) -> MatchProgress {
        var runs: [Int: Int] = [:]
        for flask in game.flasks {
            guard let bottom = flask.first else { continue }
            runs[bottom] = max(runs[bottom] ?? 0, flask.prefix { $0 == bottom }.count)
        }
        let colours = game.level.colours
        let layers = game.flasks.reduce(0) { $0 + $1.count }
        let sorted = runs.values.reduce(0, +)
        let sealed = game.complete.filter { $0 }.count
        let fraction = Double(max(0, sorted - colours)) / Double(max(1, layers - colours))
        return MatchProgress(fraction: game.solved ? 1 : min(1, fraction),
                             text: "\(sealed) of \(game.level.colours) sealed")
    }

    /// The tiles flown, of all of them.
    static func hexes(_ game: HexesGame) -> MatchProgress {
        MatchProgress(fraction: Double(game.score) / Double(max(1, game.total)), score: game.score,
                      text: "\(game.score) of \(game.total) flown")
    }

    static func blocks(_ game: BlocksGame) -> MatchProgress {
        MatchProgress(score: game.score, text: "\(game.score) points")
    }
}

/// The two race lanes: how full each is, and who's ahead.
struct MatchLanes: Equatable {
    struct Lane: Equatable {
        /// How full, from 0 to 1.
        var fill: Double
        var text: String
    }

    enum Leader: Equatable { case me, them, level }

    var mine: Lane
    var theirs: Lane
    var leader: Leader

    /// Lanes from each side's progress. A game for points fills each lane
    /// against the higher score; a race, by how far through each is.
    static func make(mine: MatchProgress?, theirs: MatchProgress?) -> MatchLanes {
        let byScore = (mine?.fraction ?? theirs?.fraction) == nil
        let value = { (p: MatchProgress?) -> Double in
            byScore ? Double(max(0, p?.score ?? 0)) : min(1, max(0, p?.fraction ?? 0))
        }
        let (m, t) = (value(mine), value(theirs))
        let top = byScore ? max(m, t, 1) : 1
        let leader: Leader = abs(m - t) < 1e-9 ? .level : m > t ? .me : .them
        return MatchLanes(mine: Lane(fill: m / top, text: mine?.text ?? "Starting"),
                          theirs: Lane(fill: t / top, text: theirs?.text ?? "Starting"),
                          leader: leader)
    }
}
