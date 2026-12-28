package au.com.sharpblue.futz.games.blocks

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import au.com.sharpblue.futz.core.GameStore

/**
 * Toy Blocks' screens' state: the front page, the game in play, and what the
 * last piece cleared (for the view to animate). Where a piece can go, and
 * what it scores, is the engine's call.
 */
class BlocksStore(val service: BlocksService) : GameStore() {
    var catalog by mutableStateOf<BlocksCatalog?>(null)
        private set
    var game by mutableStateOf<BlocksGame?>(null)
        private set
    /** The best score so far, including the game in play once it's over. */
    var best by mutableStateOf<Int?>(null)
        private set
    /** What the last piece cleared. */
    var lastClear by mutableStateOf<Clear?>(null)
        private set
    /** The game just ended with a new best score. */
    var newBest by mutableStateOf(false)
        private set

    /** A plain class: each is only equal to itself. */
    class Clear(
        /** Each cleared block: its board index and kind, as it was. */
        val blocks: List<Pair<Int, Int>>,
        val multiplier: Int,
        /** For emptying the board (0 if it didn't). */
        val bonus: Int,
        /** The how-manyth time the board's been emptied, if it was. */
        val boardClears: Int,
        val points: Int,
    )

    // MARK: Loading

    suspend fun load() {
        trying {
            val catalog = service.catalog()
            this.catalog = catalog
            best = catalog.best
            val current = service.current()
            if (game?.id != current?.id) deal(current)
        }
    }

    /** The game in progress, if there's one that isn't over. */
    val inProgress: BlocksGame? get() = game?.takeIf { !it.over }

    suspend fun start(seed: ULong? = null): Boolean = whileBusy {
        deal(service.newGame(seed))
        true
    } ?: false

    private fun deal(new: BlocksGame?) {
        game = new
        lastClear = null
        newBest = false
    }

    // MARK: Play

    /** Drops the piece in hand `slot` with its top-left at `(row, col)`. False if it doesn't fit there. */
    suspend fun place(slot: Int, row: Int, col: Int): Boolean {
        val game = inProgress ?: return false
        val shape = game.hand[slot]?.shape ?: return false
        if (!game.fits(shape, row, col)) return false
        return trying {
            val out = service.place(slot, row, col)
            val p = out.placement
            if (!p.placed) return@trying false
            if (p.rows.isNotEmpty() || p.cols.isNotEmpty()) {
                // The board as it was with the piece in, before the lines went.
                val before = game.board.toMutableList()
                for ((r, c) in shape.cells) before[(row + r) * game.size + col + c] = shape.kind
                val cleared = before.indices.filter { it / game.size in p.rows || it % game.size in p.cols }
                lastClear = Clear(cleared.mapNotNull { i -> before[i]?.let { i to it } }, p.multiplier, p.bonus, out.game.boardClears, p.points)
            }
            this.game = out.game
            if (out.game.over) {
                newBest = (out.best ?: 0) == out.game.score && out.game.score > (best ?: 0)
                best = out.best
                catalog = runCatching { service.catalog() }.getOrNull()
            }
            true
        } ?: false
    }
}
