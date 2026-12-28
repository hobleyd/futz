package au.com.sharpblue.futz.games.blocks

import au.com.sharpblue.futz.core.EngineCalling
import au.com.sharpblue.futz.core.ask
import kotlinx.serialization.Serializable

/** Toy Blocks' front page (`blocks.catalog`). */
@Serializable
data class BlocksCatalog(val played: Int, val best: Int? = null, val inProgress: Boolean)

/** A piece (core/src/blocks/shapes.rs): `[row, column]` of each block from the top-left of its bounding box. */
@Serializable
data class BlocksShape(
    val kind: Int,
    /** A tetromino's letter, or "V", "I5", "I3", "I2" or "X". */
    val code: String,
    /** What to call it: a tetromino's letter, "corner", "line of five", … */
    val name: String,
    val cells: List<List<Int>>, val rows: Int, val cols: Int,
)

@Serializable
data class BlocksHandPiece(
    val shape: BlocksShape,
    /** Whether it fits anywhere on the board. */
    val fits: Boolean,
)

/** A game (core/src/blocks/game.rs). */
@Serializable
data class BlocksGame(
    val id: String, val size: Int,
    /** Row by row: each cell the kind of block there, or null. */
    val board: List<Int?>,
    /** The pieces in hand; null where one's been placed. */
    val hand: List<BlocksHandPiece?>,
    val score: Int, val lines: Int, val bestClear: Int, val pieces: Int, val over: Boolean,
    /** Times the board's been emptied this game. */
    val boardClears: Int,
) {
    /** Whether `shape` fits with its top-left at `(row, col)`. */
    fun fits(shape: BlocksShape, row: Int, col: Int): Boolean = shape.cells.all { (r, c) ->
        row + r in 0 until size && col + c in 0 until size && board[(row + r) * size + col + c] == null
    }

    /** The rows and columns `shape` would fill there. */
    fun wouldClear(shape: BlocksShape, row: Int, col: Int): Pair<Set<Int>, Set<Int>> {
        val filled = BooleanArray(size * size) { board[it] != null }
        for ((r, c) in shape.cells) filled[(row + r) * size + col + c] = true
        val along = 0 until size
        return along.filter { r -> along.all { filled[r * size + it] } }.toSet() to along.filter { c -> along.all { filled[it * size + c] } }.toSet()
    }
}

/** What placing a piece did. */
@Serializable
data class BlocksPlacement(
    val placed: Boolean, val rows: List<Int>, val cols: List<Int>,
    /** Lines cleared at once (0 if none). */
    val multiplier: Int,
    /** For emptying the board (0 if it didn't): 100 times how many times it's been emptied this game. Part of `points`. */
    val bonus: Int,
    val points: Int,
)

@Serializable
data class BlocksPlaceResult(val placement: BlocksPlacement, val game: BlocksGame, val best: Int? = null)

/** Everything Toy Blocks asks of the engine, typed, so the store can be tested against a fake. */
interface BlocksService {
    suspend fun catalog(): BlocksCatalog
    suspend fun current(): BlocksGame?
    /**
     * With a `seed` (a match), every hand is drawn from it, so two phones get
     * the same hands while their boards take the same pieces.
     */
    suspend fun newGame(seed: ULong? = null): BlocksGame
    suspend fun place(slot: Int, row: Int, col: Int): BlocksPlaceResult
}

/** `BlocksService` over the Rust engine (`blocks.*` in core/src/api/blocks.rs). */
class EngineBlocksService(private val engine: EngineCalling) : BlocksService {
    override suspend fun catalog(): BlocksCatalog = engine.ask("blocks.catalog")
    override suspend fun current(): BlocksGame? = engine.ask("blocks.current")
    override suspend fun newGame(seed: ULong?): BlocksGame = engine.ask("blocks.new", "seed" to seed)
    override suspend fun place(slot: Int, row: Int, col: Int): BlocksPlaceResult = engine.ask("blocks.place", "slot" to slot, "row" to row, "col" to col)
}
