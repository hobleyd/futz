package au.com.sharpblue.futz.games.hexes

import au.com.sharpblue.futz.core.EngineCalling
import au.com.sharpblue.futz.core.ask
import au.com.sharpblue.futz.core.tell
import kotlinx.serialization.Serializable

/** A level (core/src/hexes/mod.rs): how many colours, how big a board, how many stacks on it. */
@Serializable
data class HexesLevel(
    val id: String, val name: String, val blurb: String, val colours: Int,
    /** Cells from the centre to the edge (2: 19 cells, 3: 37). */
    val radius: Int,
    val stacks: Int,
)

/** Hexes' front page (`hexes.catalog`): the levels and how you've done. */
@Serializable
data class HexesCatalog(val levels: List<Entry>, val inProgress: Boolean) {
    @Serializable
    data class Entry(
        val level: HexesLevel,
        /** Games finished, emptied or not. */
        val played: Int,
        /** The highest score. */
        val best: Int? = null,
        /** Boards emptied. */
        val cleared: Int,
        /** The fewest moves a board's been emptied in. */
        val bestMoves: Int? = null,
    )
}

/** A board in play (core/src/hexes/game.rs). */
@Serializable
data class HexesGame(
    val id: String, val level: HexesLevel,
    /** Each cell's place, `[q, r]` in axial coordinates (pointy-topped hexagons), row by row from the top. */
    val cells: List<List<Int>>,
    /** Each cell's tiles, bottom first, as colour numbers. */
    val stacks: List<List<Int>>,
    /** Tiles of one colour, and nothing else, that fly away. */
    val clearAt: Int,
    /** Tiles that have flown away: a point each. */
    val score: Int,
    /** Tiles dealt: the score for emptying the board. */
    val total: Int,
    /** Moves and undos. */
    val moves: Int,
    val canUndo: Boolean,
    /** The board is empty. */
    val cleared: Boolean,
    /** Cleared, or ended: recorded, nothing more to do. */
    val over: Boolean,
    /** No empty cell to move to. */
    val stuck: Boolean,
) {
    /** The cells touching `cell`. */
    fun neighbours(cell: Int): List<Int> {
        val (q, r) = cells[cell]
        return cells.indices.filter { (cells[it][0] - q to cells[it][1] - r) in around }
    }

    /** The top colour of a stack and how many of it are on top. */
    fun top(cell: Int): Pair<Int, Int>? = stacks[cell].lastOrNull()?.let { it to run(stacks[cell]) }

    companion object {
        private val around = setOf(1 to 0, 1 to -1, 0 to -1, -1 to 0, -1 to 1, 0 to 1)

        /** How many of the top colour are on top. */
        fun run(tiles: List<Int>): Int = tiles.takeLastWhile { it == tiles.last() }.size
    }
}

/** A top run that piled onto the moved stack. */
@Serializable
data class HexesGather(val from: Int, val count: Int)

/** What a move did. */
@Serializable
data class HexesMove(
    val from: Int, val to: Int, val colour: Int,
    /** Tiles taken off `from`. */
    val moved: Int,
    /** The stacks touching `to` that piled on, in order. */
    val gathered: List<HexesGather>,
    /** Tiles that flew away from `to` (0 if none did). */
    val cleared: Int,
    /** The merges the board made by itself afterwards, in order. */
    val chain: List<HexesStep>,
) {
    /** Every tile that flew away, from the move and its chain. */
    val points: Int get() = cleared + chain.sumOf { it.cleared }
}

/**
 * A merge the board made by itself as it settled: wherever two touching
 * stacks show the same colour on top, the engine moves one's top run onto
 * the other (the better place for it).
 */
@Serializable
data class HexesStep(val from: Int, val to: Int, val colour: Int, val count: Int, val cleared: Int)

@Serializable
data class HexesMoveResult(
    /** Null if it couldn't go there. */
    val move: HexesMove? = null,
    val game: HexesGame,
)

/** Everything Hexes asks of the engine, typed, so the store can be tested against a fake. */
interface HexesService {
    suspend fun catalog(): HexesCatalog
    suspend fun current(): HexesGame?
    /** With a `seed` (a match), the same seed deals the same board on any phone. */
    suspend fun newGame(level: String, seed: ULong? = null): HexesGame
    suspend fun move(from: Int, to: Int): HexesMoveResult
    suspend fun undo(): HexesGame
    suspend fun restart(): HexesGame
    suspend fun finish(): HexesGame
    suspend fun abandon()
}

/** `HexesService` over the Rust engine (`hexes.*` in core/src/api/hexes.rs). */
class EngineHexesService(private val engine: EngineCalling) : HexesService {
    override suspend fun catalog(): HexesCatalog = engine.ask("hexes.catalog")
    override suspend fun current(): HexesGame? = engine.ask("hexes.current")
    override suspend fun newGame(level: String, seed: ULong?): HexesGame = engine.ask("hexes.new", "level" to level, "seed" to seed)
    override suspend fun move(from: Int, to: Int): HexesMoveResult = engine.ask("hexes.move", "from" to from, "to" to to)
    override suspend fun undo(): HexesGame = engine.ask("hexes.undo")
    override suspend fun restart(): HexesGame = engine.ask("hexes.restart")
    override suspend fun finish(): HexesGame = engine.ask("hexes.finish")
    override suspend fun abandon() = engine.tell("hexes.abandon")
}
