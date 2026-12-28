package au.com.sharpblue.futz.games.hexes

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import au.com.sharpblue.futz.core.GameStore

/**
 * Hexes' screens' state: the front page, the board in play, which stack is
 * picked up, and the last move (for the view to animate). Where a stack can
 * go, and what piles on, is the engine's call.
 */
class HexesStore(val service: HexesService) : GameStore() {
    var catalog by mutableStateOf<HexesCatalog?>(null)
        private set
    var game by mutableStateOf<HexesGame?>(null)
        private set
    /** The stack picked up, to move. */
    var selected by mutableStateOf<Int?>(null)
        private set
    /** The last move, for the view to animate. */
    var lastMove by mutableStateOf<Played?>(null)
        private set
    /** The last tap that couldn't do anything, for a shake and a buzz. */
    var refused by mutableStateOf<Refusal?>(null)
        private set

    // Plain classes: each is only equal to itself.
    /** A move, and the stacks before it. */
    class Played(val move: HexesMove, val before: List<List<Int>>)
    class Refusal(val cell: Int)

    // MARK: Loading

    suspend fun load() {
        trying {
            catalog = service.catalog()
            val current = service.current()
            if (game?.id != current?.id) deal(current)
        }
    }

    /** The board in progress, if there's one that isn't over. */
    val inProgress: HexesGame? get() = game?.takeIf { !it.over }

    suspend fun start(level: String, seed: ULong? = null): Boolean = whileBusy {
        deal(service.newGame(level, seed))
        true
    } ?: false

    suspend fun abandon() {
        trying {
            service.abandon()
            deal(null)
            catalog = service.catalog()
        }
    }

    private fun deal(new: HexesGame?) {
        game = new
        selected = null
        lastMove = null
        refused = null
    }

    // MARK: Play

    /**
     * A tap on a cell: pick up its stack, put it down, pick up another
     * instead, or move the one picked up onto it if it's empty.
     */
    suspend fun tap(cell: Int) {
        val game = inProgress ?: return
        val empty = (game.stacks.getOrNull(cell) ?: return).isEmpty()
        val from = selected
        if (from == null || !empty) {
            if (empty) refused = Refusal(cell) else selected = cell.takeIf { it != from }
            return
        }
        selected = null
        trying {
            val out = service.move(from, cell)
            if (out.move != null) {
                lastMove = Played(out.move, game.stacks)
                this.game = out.game
                if (out.game.over) refresh()
            } else {
                refused = Refusal(cell)
            }
        }
    }

    suspend fun undo() = replace { service.undo() }
    suspend fun restart() = replace { service.restart() }

    /** Ends the game for the score so far. */
    suspend fun finish() {
        replace { service.finish() }
        refresh()
    }

    private suspend fun refresh() {
        catalog = runCatching { service.catalog() }.getOrNull()
    }

    private suspend fun replace(call: suspend () -> HexesGame) {
        if (inProgress == null) return
        trying {
            game = call()
            selected = null
            lastMove = null
        }
    }
}
