package au.com.sharpblue.futz.games.bus

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import au.com.sharpblue.futz.core.GameStore
import au.com.sharpblue.futz.core.appScope
import au.com.sharpblue.futz.core.now
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * Bus Stop's screens' state: the front page, the game as the engine has it,
 * and the scene on screen, which plays through what each bus sent did. You
 * can send another bus before the last has finished loading: it sets off at
 * once, and its boarding queues up behind.
 *
 * `pace` slows (or, at 0, skips) the pauses between steps.
 */
class BusStore(val service: BusService, private val scope: CoroutineScope = appScope, private val pace: Double = 1.0) : GameStore() {
    var catalog by mutableStateOf<BusCatalog?>(null)
        private set
    /** The game as it stands, which the scene may still be catching up with. */
    var game by mutableStateOf<BusGame?>(null)
        private set
    var scene by mutableStateOf<BusScene?>(null)
        private set
    /** The furthest level reached from where this game started, counting this one once it's over. */
    val best: Int? get() = catalog?.starts?.firstOrNull { it.start == game?.start }?.best
    /** The level just finished, while the scene pauses on it. */
    var cleared by mutableStateOf<Int?>(null)
        private set
    /** The game's over, and the scene's shown why. */
    var ended by mutableStateOf(false)
        private set
    var newBest by mutableStateOf(false)
        private set
    /** The last bus tapped that couldn't go. */
    var refused by mutableStateOf<Refusal?>(null)
        private set

    /** Counts the undos: after each, the street's drawn afresh. */
    var undos by mutableStateOf(0)
        private set

    /** A plain class: each is only equal to itself. */
    class Refusal(val bus: Int)

    private sealed interface Beat {
        /** Wait for a bus to reach its stop. (It set off when it was sent.) */
        data class Arriving(val bus: Int) : Beat
        data class Step(val step: BusStep) : Beat
        data class Cleared(val next: BusGame) : Beat
        data object Ended : Beat
    }

    private val script = ArrayDeque<Beat>()
    /** When each bus on its way will be at its stop. */
    private val arrivals = HashMap<Int, Double>()
    /** When the last person to board each bus will be on it. */
    private val boarded = HashMap<Int, Double>()
    private var playing: Job? = null

    // MARK: Loading

    suspend fun load() {
        trying {
            catalog = service.catalog()
            val current = service.current()
            // A finished game's save is gone, but its last scene may be on screen.
            if (game?.id != current?.id && (game?.over != true || current != null)) deal(current)
        }
    }

    /** The game in progress, if there's one that isn't over. */
    val inProgress: BusGame? get() = game?.takeIf { !it.over }

    /** Starts a game from `start` (a `BusStart`'s id). */
    suspend fun start(start: String): Boolean = whileBusy {
        deal(service.newGame(start))
        true
    } ?: false

    private fun deal(new: BusGame?) {
        playing?.cancel()
        playing = null
        script.clear()
        arrivals.clear()
        boarded.clear()
        game = new
        scene = new?.let(::BusScene)
        cleared = null
        ended = false
        newBest = false
        refused = null
    }

    // MARK: Play

    /** Sends a bus to a stop, if it's at the front of its lane and there's a stop free. */
    suspend fun send(bus: Int) {
        // Still showing the end of the last level: these buses have all gone.
        val game = inProgress?.takeIf { scene?.level == it.level } ?: return
        trying {
            val out = service.send(bus)
            if (this.game?.id != game.id) return@trying
            if (out.steps.isEmpty()) {
                refused = Refusal(bus)
                return@trying
            }
            this.game = out.game
            // Off it goes, even if the last bus is still loading: a bus that
            // sat there till then would look as if the tap had been missed.
            show(out.steps[0])
            val beats = mutableListOf<Beat>(Beat.Arriving(bus))
            out.steps.drop(1).mapTo(beats) { Beat.Step(it) }
            if (out.cleared) beats += Beat.Cleared(out.game)
            if (out.game.over) {
                beats += Beat.Ended
                newBest = out.game.level > maxOf(best ?: 0, game.start.level)
                catalog = runCatching { service.catalog() }.getOrNull()
            }
            play(beats)
        }
    }

    /** Takes back the last bus sent this level. Anything it's still doing on screen is dropped. */
    suspend fun undo() {
        val game = game?.takeIf { it.canUndo } ?: return
        trying {
            val back = service.undo()
            if (this.game?.id != game.id) return@trying
            deal(back)
            undos += 1
        }
    }

    private fun play(beats: List<Beat>) {
        script += beats
        if (playing != null) return
        // Cancelled if another game's started meanwhile.
        playing = scope.launch {
            while (script.isNotEmpty()) {
                when (val beat = script.removeFirst()) {
                    is Beat.Arriving -> arrivals.remove(beat.bus)?.let { pause((it - now()) * 1000) }
                    is Beat.Step -> {
                        val step = beat.step
                        // Not until the last one's on.
                        if (step.kind == BusStep.Kind.Left) boarded.remove(step.bus)?.let { pause((it - now()) * 1000) }
                        show(step)
                        if (step.kind == BusStep.Kind.Boarded) boarded[step.bus] = now() + WalkTiming.BOARD
                        pause(hurried(if (step.kind == BusStep.Kind.Boarded) 150.0 else 260.0))
                    }
                    is Beat.Cleared -> {
                        cleared = scene?.level
                        pause(1500.0)
                        cleared = null
                        arrivals.clear()
                        boarded.clear()
                        scene = BusScene(beat.next)
                        pause(300.0)
                    }
                    Beat.Ended -> {
                        pause(500.0)
                        ended = true
                    }
                }
            }
            playing = null
        }
    }

    /** Applies a step, and works out when any bus it sets off to a stop gets there. */
    private fun show(step: BusStep) {
        val before = scene ?: return
        val after = before.after(step)
        scene = after
        for ((old, new) in before.buses.zip(after.buses)) {
            if (old.place == new.place || new.place !is BusScene.Bus.Place.Stop) continue
            val waited = old.place is BusScene.Bus.Place.Waiting
            arrivals[new.id] = now() + BusTiming.TO_STOP + if (waited) BusTiming.GAP else 0.0
        }
    }

    /** Less of a wait if another bus has been sent since. */
    private fun hurried(ms: Double) = if (script.any { it is Beat.Arriving }) ms * 0.4 else ms

    private suspend fun pause(ms: Double) {
        if (pace > 0 && ms > 0) delay((ms * pace).toLong())
    }

    /** Waits for the scene to catch up with the game. */
    suspend fun settled() {
        playing?.join()
    }
}
