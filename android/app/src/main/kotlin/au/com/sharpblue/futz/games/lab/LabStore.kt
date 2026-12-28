package au.com.sharpblue.futz.games.lab

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import au.com.sharpblue.futz.core.GameStore

/**
 * Mad Lab's screens' state: the front page, the rack in play, which flask is
 * picked up, the last pour (for the view to animate) and the hint. Whether a
 * pour can happen is the engine's call.
 */
class LabStore(val service: LabService) : GameStore() {
    var catalog by mutableStateOf<LabCatalog?>(null)
        private set
    var game by mutableStateOf<LabGame?>(null)
        private set
    /** The flask picked up, to pour from. */
    var selected by mutableStateOf<Int?>(null)
        private set
    var hint by mutableStateOf<LabHint?>(null)
        private set
    /** The last pour made, for the view to animate. */
    var lastPour by mutableStateOf<Pour?>(null)
        private set
    /** The last tap that couldn't do anything, for a shake and a buzz. */
    var refused by mutableStateOf<Refusal?>(null)
        private set

    // Plain classes: each is only equal to itself.
    class Pour(val from: Int, val to: Int, val count: Int, val reagent: Int)
    class Refusal(val flask: Int)

    // MARK: Loading

    suspend fun load() {
        trying {
            catalog = service.catalog()
            val current = service.current()
            if (game?.id != current?.id) deal(current)
        }
    }

    /** The rack in progress, if there's one that isn't solved. */
    val inProgress: LabGame? get() = game?.takeIf { !it.solved }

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

    private fun deal(new: LabGame?) {
        game = new
        selected = null
        hint = null
        lastPour = null
        refused = null
    }

    // MARK: Play

    /** Whether a flask has anything to pour: not empty, not sealed. */
    fun canPick(flask: Int): Boolean = game?.let { it.flasks.getOrNull(flask)?.isNotEmpty() == true && !it.complete[flask] } ?: false

    /** A tap on a flask: pick it up, put it down, or pour into it. */
    suspend fun tap(flask: Int) {
        val game = inProgress ?: return
        val from = selected
        if (from == null) {
            if (canPick(flask)) selected = flask else refused = Refusal(flask)
            return
        }
        selected = null
        if (from == flask) return
        val reagent = game.flasks[from].lastOrNull() ?: return
        trying {
            val out = service.pour(from, flask)
            if (out.poured > 0) {
                this.game = out.game
                lastPour = Pour(from, flask, out.poured, reagent)
                hint = null
                if (out.game.solved) catalog = runCatching { service.catalog() }.getOrNull()
            } else {
                refused = Refusal(flask)
                if (canPick(flask)) selected = flask
            }
        }
    }

    suspend fun undo() = replace { service.undo() }
    suspend fun restart() = replace { service.restart() }

    private suspend fun replace(call: suspend () -> LabGame) {
        if (inProgress == null) return
        trying {
            game = call()
            selected = null
            hint = null
            lastPour = null
        }
    }

    suspend fun askHint() {
        if (inProgress == null) return
        trying {
            val out = service.hint()
            game = out.game
            hint = out.hint
            selected = null
        }
    }
}
