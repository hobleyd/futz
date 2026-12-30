package au.com.sharpblue.futz.history

import au.com.sharpblue.futz.core.EngineCalling
import au.com.sharpblue.futz.core.ask
import kotlinx.serialization.Serializable

/** A game with past results to look back on, by the engine's name for it. */
enum class PastGame(val id: String) {
    Sudoku("sudoku"), Anagram("anagram"), Lab("lab"), Blocks("blocks"), Hexes("hexes"), Bus("bus"), Arrows("arrows")
}

/** A game's past results (core/src/api/history.rs). */
@Serializable
data class History(
    /** The id of the level finished last; null if nothing has been. */
    val latest: String? = null,
    val levels: List<Level>,
) {
    @Serializable
    data class Level(val id: String, val name: String, val graphs: List<Graph>)

    @Serializable
    data class Graph(
        val name: String,
        val lowerIsBetter: Boolean,
        /** How many there have been. `results` may only be the last of them. */
        val count: Int,
        val best: Mark,
        /** What to mark up the side, lowest first. */
        val marks: List<Mark>,
        /** Oldest first. */
        val results: List<Result>,
    ) {
        /** How far up the graph a value goes: 0 at the bottom, 1 at the top. */
        fun height(value: Double): Float {
            val (low, high) = marks.first().value to marks.last().value
            return ((value - low) / (high - low)).toFloat()
        }

        /** How far along the nth result shown goes, from 0 to 1. One on its own goes in the middle. */
        fun along(index: Int): Float = if (results.size < 2) 0.5f else index / (results.size - 1f)

        /** The result nearest to that far along. */
        fun nearest(along: Float): Int = results.indices.minBy { kotlin.math.abs(along(it) - along) }
    }

    @Serializable
    data class Mark(val value: Double, val text: String)

    @Serializable
    data class Result(
        /** Which attempt at the level it was, from 1. */
        val number: Int,
        val value: Double,
        val text: String,
        /** Seconds since 1970. */
        val at: Long,
    )
}

interface HistoryService {
    suspend fun results(game: PastGame): History
}

/** `HistoryService` over the Rust engine (`history.*` in core/src/api/history.rs). */
class EngineHistoryService(private val engine: EngineCalling) : HistoryService {
    override suspend fun results(game: PastGame): History = engine.ask("history.results", "game" to game.id)
}
