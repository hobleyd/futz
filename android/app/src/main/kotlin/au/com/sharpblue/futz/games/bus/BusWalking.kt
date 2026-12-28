package au.com.sharpblue.futz.games.bus

import androidx.compose.ui.geometry.Offset
import kotlin.math.exp
import kotlin.math.max

/**
 * How long people take, in seconds. The store holds a bus until the last
 * one's on, so both it and the view go by this.
 */
object WalkTiming {
    /** From the front of the queue onto the bus. */
    const val BOARD = 0.5
}

/**
 * Someone moving up their queue, in places from the front (0). When the queue
 * moves again before they've got there, the next walk carries on at the speed
 * this one had reached, so a steady stream of boarding is a steady walk, not a
 * stop and start for each person who gets on. Times are
 * [au.com.sharpblue.futz.core.now]'s, and `speed` is in places a second at
 * the start: negative is forwards.
 */
class QueueWalk(val from: Double, val to: Double, val start: Double, val speed: Double = 0.0) {
    /** People further back are slower to respond, so a move ripples down the queue. */
    private val quickness = 14 / (1 + 0.04 * to)

    /** Until they're as good as there. */
    val duration: Double get() = 8 / quickness

    // A critically damped spring: it eases in without overshooting.
    private val a = from - to
    private val b = speed + quickness * a
    private fun time(now: Double) = max(0.0, now - start)

    fun place(now: Double): Double = time(now).let { t -> to + (a + b * t) * exp(-quickness * t) }
    fun speed(now: Double): Double = time(now).let { t -> (b - quickness * (a + b * t)) * exp(-quickness * t) }
}

/**
 * Someone walking from the front of their queue onto a bus. `from` is their
 * place in the queue as they set off: they may still have been moving up.
 */
class BoardingWalk(val from: Double, val start: Double) {
    /** How far they've got, 0 to 1: quickly up to a walk, slowing a little to step on. */
    fun progress(now: Double): Double {
        val t = ((now - start) / WalkTiming.BOARD).coerceIn(0.0, 1.0)
        val (up, down) = 0.15 to 0.3
        val top = 1 / (1 - up / 2 - down / 2)
        return when {
            t < up -> top * t * t / (2 * up)
            t <= 1 - down -> top * (t - up / 2)
            else -> 1 - top * (1 - t) * (1 - t) / (2 * down)
        }
    }

    companion object {
        /** Along the pavement, then down into the bus. */
        fun point(p: Double, from: Offset, to: Offset): Offset {
            val t = p.toFloat()
            val u = 1 - t
            val mid = Offset(from.x + (to.x - from.x) * 0.5f, from.y)
            return from * (u * u * u) + mid * (3 * u * u * t) + Offset(to.x, from.y) * (3 * u * t * t) + to * (t * t * t)
        }
    }
}
