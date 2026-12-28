package au.com.sharpblue.futz.games.bus

import androidx.compose.ui.geometry.Offset
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/** Where a bus is and which way it's pointing (0: right, -π/2: up), in dp and radians. */
data class BusPose(val center: Offset, val heading: Float, val scale: Float)

/**
 * How long the driving takes, in seconds. The store waits for a bus to
 * arrive before anyone boards, so both it and the view go by these.
 */
object BusTiming {
    const val TO_STOP = 1.0
    /** A bus that's been waiting for its stop gives the last one time to clear. */
    const val GAP = 0.3
    const val LEAVE = 1.2
    const val CREEP = 0.55
}

/** How big a bus is, in dp, before it's scaled. */
object BusSize {
    const val LENGTH = 116f
    const val WIDTH = 48f
    /** From the front axle to the back. */
    const val WHEELBASE = 66f
}

/**
 * A line to drive along: straights and curves, measured, so a bus can be put
 * so far along it. Past either end it carries straight on.
 */
class BusRoute(from: Offset, private val startHeading: Float) {
    private val points = mutableListOf(from)
    private val lengths = mutableListOf(0f)
    private var endHeading = startHeading

    val length: Float get() = lengths.last()
    val end: Offset get() = points.last()

    fun line(to: Offset) {
        if ((to - end).getDistance() <= 0.01f) return
        endHeading = heading(end, to)
        add(to)
    }

    fun curve(to: Offset, a: Offset, b: Offset) {
        val o = end
        val steps = 40
        for (i in 1..steps) {
            val t = i / steps.toFloat()
            val u = 1 - t
            add(o * (u * u * u) + a * (3 * u * u * t) + b * (3 * u * t * t) + to * (t * t * t))
        }
        endHeading = heading(b, to)
    }

    private fun add(p: Offset) {
        lengths += length + (p - end).getDistance()
        points += p
    }

    fun point(s: Float): Offset {
        if (s <= 0) return points[0] + along(startHeading) * s
        if (s >= length) return end + along(endHeading) * (s - length)
        val i = lengths.indexOfFirst { it >= s }.coerceAtLeast(1)
        val part = (s - lengths[i - 1]) / max(0.0001f, lengths[i] - lengths[i - 1])
        return points[i - 1] + (points[i] - points[i - 1]) * part
    }

    /**
     * A bus with its middle `s` along: both axles are on the line, so on a
     * bend the body cuts the corner and swings round as a real one does.
     */
    fun place(s: Float, wheelbase: Float): Pair<Offset, Float> {
        val front = point(s + wheelbase / 2)
        val rear = point(s - wheelbase / 2)
        return (front + rear) / 2f to heading(rear, front)
    }

    private fun heading(a: Offset, b: Offset) = atan2(b.y - a.y, b.x - a.x)
    private fun along(heading: Float) = Offset(cos(heading), sin(heading))
}

/** One journey: a route, driven from a standstill. Times are [au.com.sharpblue.futz.core.now]'s. */
class BusDrive(val kind: Kind, val route: BusRoute, val from: BusPose, val toScale: Float, val start: Double, val duration: Double) {
    /**
     * The shares of the time spent speeding up and braking. A bus leaving is
     * still speeding up as it goes out of sight.
     */
    enum class Kind(val up: Double, val down: Double) { ToStop(0.3, 0.5), Leaving(0.85, 0.0), Creeping(0.4, 0.5) }

    val end: Double get() = start + duration

    private fun time(now: Double) = ((now - start) / duration).coerceIn(0.0, 1.0)

    /** How much of the route's been driven at `t`: speed rises steadily, holds, then falls steadily to a stop. */
    fun travelled(t: Double): Double {
        val (up, down) = kind.up to kind.down
        val top = 1 / (1 - up / 2 - down / 2)
        return when {
            t < up -> top * t * t / (2 * up)
            t <= 1 - down -> top * (t - up / 2)
            else -> 1 - top * (1 - t) * (1 - t) / (2 * down)
        }
    }

    fun pose(now: Double): BusPose {
        val done = travelled(time(now)).toFloat()
        val scale = from.scale + (toScale - from.scale) * done
        val (center, heading) = route.place(route.length * done, BusSize.WHEELBASE * scale)
        return BusPose(center, heading, scale)
    }

    val last: BusPose get() = pose(Double.MAX_VALUE)

    fun braking(now: Double): Boolean = kind.down > 0 && time(now) > 1 - kind.down && time(now) < 1

    /** Indicators, while pulling in or out: on and off. */
    fun indicating(now: Double): Boolean {
        val t = now - start
        if (kind == Kind.Creeping || t >= duration) return false
        return (kind == Kind.ToStop || t < 0.7) && (max(0.0, t) / 0.17).toInt() % 2 == 0
    }
}

/** The road the buses use: the bays, and the lane that runs past them. */
data class BusRoad(val bayY: Float, val laneY: Float, val width: Float) {
    /** Out of the depot, round onto the road and into the bay at `x`, facing whichever way it's gone. */
    fun toBay(from: BusPose, x: Float): BusRoute {
        val route = BusRoute(from.center, from.heading)
        val o = from.center
        val way = if (x >= o.x - 1) 1f else -1f
        // Straight for the last bit, so the back's come round too: parked square.
        val end = Offset(x - way * (BusSize.WHEELBASE / 2 + 1), bayY)
        if (abs(x - o.x) > 190) {
            // Along the road a way first, then across into the bay.
            val corner = 60f
            route.line(Offset(o.x, max(laneY + corner, min(o.y, laneY + corner))))
            val turn = route.end
            route.curve(Offset(o.x + way * corner, laneY), Offset(o.x, turn.y - (turn.y - laneY) * 0.6f), Offset(o.x + way * corner * 0.4f, laneY))
            val pullIn = Offset(end.x - way * 90, laneY)
            route.line(pullIn)
            route.curve(end, Offset(pullIn.x + way * 45, laneY), Offset(end.x - way * 45, bayY))
        } else {
            // Straight across: a bay right opposite takes a swing out first.
            route.line(Offset(o.x, min(o.y, laneY + 70)))
            route.curve(end, Offset(o.x, laneY - 10), Offset(end.x - way * 55, bayY))
        }
        route.line(Offset(x, bayY))
        return route
    }

    /** Out of the bay into the road, and away. */
    fun away(from: BusPose): BusRoute {
        val route = BusRoute(from.center, from.heading)
        val way = if (cos(from.heading) >= 0) 1f else -1f
        val o = from.center
        val out = Offset(o.x + way * 88, laneY)
        route.curve(out, Offset(o.x + way * 38, o.y), Offset(out.x - way * 42, laneY))
        val edge = if (way > 0) width + BusSize.LENGTH else -BusSize.LENGTH
        if ((edge - out.x) * way > 1) route.line(Offset(edge, laneY))
        return route
    }
}

const val UP = (-PI / 2).toFloat()
