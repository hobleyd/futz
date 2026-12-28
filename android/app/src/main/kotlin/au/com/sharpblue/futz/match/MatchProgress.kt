package au.com.sharpblue.futz.match

import au.com.sharpblue.futz.games.blocks.BlocksGame
import au.com.sharpblue.futz.games.hexes.HexesGame
import au.com.sharpblue.futz.games.lab.LabGame
import au.com.sharpblue.futz.games.sudoku.SudokuGame
import kotlinx.serialization.Serializable
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/** How far a player's got, sent to the other phone after every move, for the race lanes in the match bar. */
@Serializable
data class MatchProgress(
    /** How far through, from 0 to 1, for a game with a finish line. */
    val fraction: Double? = null,
    /** The score, for a game scored by points. */
    val score: Int? = null,
    /** A few words on it ("52 of 64 filled"). */
    val text: String,
) {
    companion object {
        /** The squares filled in (without a clash) of those that started empty. */
        fun of(game: SudokuGame): MatchProgress {
            val open = max(1, game.cells.count { !it.given })
            val filled = game.cells.count { !it.given && it.value != 0 && !it.conflict }
            return MatchProgress(if (game.solved) 1.0 else filled.toDouble() / open, text = "$filled of $open filled")
        }

        /**
         * The layers sorted: each reagent's longest run from the bottom of a
         * flask, as a share of all the layers. A layer of each reagent at the
         * bottom of some flask is where a rack starts, so that counts as none.
         */
        fun of(game: LabGame): MatchProgress {
            val runs = HashMap<Int, Int>()
            for (flask in game.flasks) {
                val bottom = flask.firstOrNull() ?: continue
                runs[bottom] = max(runs[bottom] ?: 0, flask.takeWhile { it == bottom }.size)
            }
            val colours = game.level.colours
            val fraction = max(0, runs.values.sum() - colours).toDouble() / max(1, game.flasks.sumOf { it.size } - colours)
            return MatchProgress(if (game.solved) 1.0 else min(1.0, fraction), text = "${game.complete.count { it }} of $colours sealed")
        }

        /** The tiles flown, of all of them. */
        fun of(game: HexesGame) = MatchProgress(game.score.toDouble() / max(1, game.total), game.score, "${game.score} of ${game.total} flown")

        fun of(game: BlocksGame) = points(game.score)

        fun points(score: Int) = MatchProgress(score = score, text = "$score points")
    }
}

/** The two race lanes: how full each is, and who's ahead. */
data class MatchLanes(val mine: Lane, val theirs: Lane, val leader: Leader) {
    /** `fill`: how full, from 0 to 1. */
    data class Lane(val fill: Double, val text: String)

    enum class Leader { Me, Them, Level }

    companion object {
        /**
         * Lanes from each side's progress. A game for points fills each lane
         * against the higher score; a race, by how far through each is.
         */
        fun make(mine: MatchProgress?, theirs: MatchProgress?): MatchLanes {
            val byScore = (mine?.fraction ?: theirs?.fraction) == null
            fun value(p: MatchProgress?) = if (byScore) max(0, p?.score ?: 0).toDouble() else (p?.fraction ?: 0.0).coerceIn(0.0, 1.0)
            val (m, t) = value(mine) to value(theirs)
            val top = if (byScore) maxOf(m, t, 1.0) else 1.0
            return MatchLanes(Lane(m / top, mine?.text ?: "Starting"), Lane(t / top, theirs?.text ?: "Starting"),
                if (abs(m - t) < 1e-9) Leader.Level else if (m > t) Leader.Me else Leader.Them)
        }
    }
}
