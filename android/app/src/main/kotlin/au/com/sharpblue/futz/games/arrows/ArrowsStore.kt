package au.com.sharpblue.futz.games.arrows

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import au.com.sharpblue.futz.core.GameStore
import au.com.sharpblue.futz.core.appScope
import au.com.sharpblue.futz.core.now
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * Arrows' screens' state: the front page, the cube in play, and the arrows
 * on the move. Several can be moving at once: a tap needn't wait for the
 * last arrow to finish.
 *
 * `pace` slows (or, at 0, skips) the slides.
 */
class ArrowsStore(val service: ArrowsService, private val scope: CoroutineScope = appScope, private val pace: Double = 1.0) : GameStore() {
    var catalog by mutableStateOf<ArrowsCatalog?>(null)
        private set
    var game by mutableStateOf<ArrowsGame?>(null)
        private set
    /** Arrows sliding, till they've gone or come back. */
    var slides by mutableStateOf<List<Slide>>(emptyList())
        private set

    /** An arrow on the move, for the view to draw. A plain class: each is only equal to itself. */
    class Slide(
        val arrow: CubeArrow,
        /** Empty squares its head crosses. */
        val clear: Int,
        /** The arrow it hits, if it's a miss. */
        val hit: Int?,
        val start: Double,
    ) {
        /** Longer the further it has to go, but never long to wait for. */
        val duration: Double get() = if (hit != null) 0.5 + 0.03 * clear else 0.24 + 0.035 * (clear + arrow.cells.size)
    }

    /** Taps the engine hasn't answered yet. */
    private val asking = HashSet<Int>()

    // MARK: Loading

    suspend fun load() {
        trying {
            catalog = service.catalog()
            val current = service.current()
            // A cleared cube's save is gone, but it may still be on screen.
            if (game?.id != current?.id && (game?.solved != true || current != null)) deal(current)
        }
    }

    /** The cube in progress, if there's one that isn't cleared. */
    val inProgress: ArrowsGame? get() = game?.takeIf { !it.solved }

    /** The cube's clear, and the last arrow's been seen to go. */
    val finished: Boolean get() = game?.solved == true && slides.isEmpty()

    suspend fun start(level: String): Boolean = whileBusy {
        deal(service.newGame(level))
        true
    } ?: false

    suspend fun restart() {
        if (inProgress != null) trying { deal(service.restart()) }
    }

    private fun deal(new: ArrowsGame?) {
        game = new
        slides = emptyList()
        asking.clear()
    }

    // MARK: Play

    /**
     * Sends an arrow the way it points. One still coming back from a miss
     * has to get there first, so a double tap isn't two misses.
     */
    suspend fun tap(id: Int) {
        val arrow = game?.arrows?.firstOrNull { it.id == id } ?: return
        if (slides.any { it.arrow.id == id } || !asking.add(id)) return
        try {
            trying {
                val out = service.tap(id)
                val game = game?.takeIf { it.id == out.game.id } ?: return@trying
                // An answer can be overtaken by a later one, which includes it.
                // The slide first: a cube isn't finished till its last arrow's gone.
                slide(Slide(arrow, out.slide.clear, out.slide.hit, now()))
                if (out.game.taps > game.taps) this.game = out.game
                if (out.game.solved) catalog = runCatching { service.catalog() }.getOrNull()
            }
        } finally {
            asking.remove(id)
        }
    }

    private fun slide(slide: Slide) {
        if (pace <= 0) return
        slides = slides + slide
        scope.launch {
            delay((slide.duration * pace * 1000).toLong())
            slides = slides - slide
        }
    }
}
