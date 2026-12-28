package au.com.sharpblue.futz.games.arrows

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import kotlin.math.abs
import kotlin.math.acos
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

data class Vec3(val x: Double, val y: Double, val z: Double) {
    operator fun plus(o: Vec3) = Vec3(x + o.x, y + o.y, z + o.z)
    operator fun minus(o: Vec3) = Vec3(x - o.x, y - o.y, z - o.z)
    operator fun times(k: Double) = Vec3(x * k, y * k, z * k)
    infix fun dot(o: Vec3) = x * o.x + y * o.y + z * o.z
    infix fun cross(o: Vec3) = Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x)
}

/** A turn, as a unit quaternion. */
data class Turn(val w: Double, val v: Vec3) {
    /** This turn after `o`. */
    operator fun times(o: Turn) = Turn(w * o.w - (v dot o.v), o.v * w + v * o.w + (v cross o.v))
    val inverse: Turn get() = Turn(w, v * -1.0)
    val normalized: Turn get() = sqrt(w * w + (v dot v)).let { Turn(w / it, v * (1 / it)) }

    fun act(p: Vec3): Vec3 {
        val t = (v cross p) * 2.0
        return p + t * w + (v cross t)
    }

    /** `u` of the way from this to `end`, the short way round. */
    fun slerp(end: Turn, u: Double): Turn {
        val cosine = w * end.w + (v dot end.v)
        val to = if (cosine < 0) Turn(-end.w, end.v * -1.0) else end
        val angle = acos(min(1.0, abs(cosine)))
        val (a, b) = if (angle < 1e-4) 1 - u to u else sin((1 - u) * angle) / sin(angle) to sin(u * angle) / sin(angle)
        return Turn(w * a + to.w * b, v * a + to.v * b).normalized
    }

    companion object {
        /** By `angle` radians round `axis`, which needn't be of length 1. */
        fun by(angle: Double, axis: Vec3): Turn = Turn(cos(angle / 2), axis * (sin(angle / 2) / sqrt(axis dot axis)))
    }
}

private val X = Vec3(1.0, 0.0, 0.0)
private val Y = Vec3(0.0, 1.0, 0.0)
private val Z = Vec3(0.0, 0.0, 1.0)

/**
 * A face of the cube, which reaches from -1 to 1 along each axis (x right, y
 * up, z towards you). Faces are numbered as the engine's: front, right,
 * back, left, top, bottom, before any turning, and laid out the same way
 * (core/src/arrows/cube.rs).
 *
 * `square` is the turn that brings it round to you, face on and the right way up.
 */
class CubeFace(val normal: Vec3, val right: Vec3, val up: Vec3, square: Turn) {
    /** Which way another face is, going over the edge to it, as (x, y) on this one. */
    fun way(other: CubeFace) = Offset((other.normal dot right).toFloat(), -(other.normal dot up).toFloat())

    /** The turn that brings this face round to you, a little askew so its neighbours show. */
    val facing: Turn = Turn.by(0.38, X) * Turn.by(-0.45, Y) * square

    companion object {
        private const val QUARTER = Math.PI / 2
        val all = listOf(
            CubeFace(Z, X, Y, Turn.by(0.0, Y)),
            CubeFace(X, Z * -1.0, Y, Turn.by(-QUARTER, Y)),
            CubeFace(Z * -1.0, X * -1.0, Y, Turn.by(2 * QUARTER, Y)),
            CubeFace(X * -1.0, Z, Y, Turn.by(QUARTER, Y)),
            CubeFace(Y, X, Z * -1.0, Turn.by(QUARTER, X)),
            CubeFace(Y * -1.0, X, Z, Turn.by(-QUARTER, X)),
        )

        /** What a face is called: a letter, drawn on it. */
        fun name(i: Int) = "ABCDEF"[i].toString()
    }
}

/**
 * The cube as it's seen: turned, in perspective, on a screen of some size.
 * Places on a face are in squares from its top left corner, `squares` along an edge.
 */
class CubeView(val turn: Turn, val size: Size, val squares: Int) {
    private val scale = min(size.width, size.height) / 2.0 / 1.76

    /** How squarely a face is turned to you: 1 is face on; 0, it's out of sight. */
    fun facing(face: Int): Double = turn.act(CubeFace.all[face].normal).z.let { if (it * DISTANCE > 1) it else 0.0 }

    fun project(p: Offset, face: Int): Offset {
        val f = CubeFace.all[face]
        val at = turn.act(f.normal + f.right * (2.0 * p.x / squares - 1) - f.up * (2.0 * p.y / squares - 1))
        val k = scale * DISTANCE / (DISTANCE - at.z)
        return Offset((size.width / 2 + at.x * k).toFloat(), (size.height / 2 - at.y * k).toFloat())
    }

    /** The place on the cube under a point of the screen, if it's on it. */
    fun place(point: Offset): Pair<Int, Offset>? {
        val eye = Vec3(0.0, 0.0, DISTANCE)
        val through = Vec3((point.x - size.width / 2) / scale, (size.height / 2 - point.y) / scale, 0.0)
        // Turned back the other way, so the cube's square on.
        val from = turn.inverse.act(eye)
        val along = turn.inverse.act(through - eye)
        for ((i, f) in CubeFace.all.withIndex()) {
            if (facing(i) <= 0) continue
            val p = from + along * ((1 - (f.normal dot from)) / (f.normal dot along))
            val (x, y) = (p dot f.right) to -(p dot f.up)
            if (abs(x) <= 1 && abs(y) <= 1) return i to Offset(((x + 1) / 2 * squares).toFloat(), ((y + 1) / 2 * squares).toFloat())
        }
        return null
    }

    /** The arrow under a point of the screen: the nearest, if a finger's landed just beside it. */
    fun arrow(point: Offset, arrows: List<CubeArrow>): Int? {
        val (face, at) = place(point) ?: return null
        return arrows.flatMap { arrow -> arrow.cells.filter { it[0] == face }.map { arrow.id to hypot(it[2] + 0.5f - at.x, it[1] + 0.5f - at.y) } }
            .filter { it.second < 1.1f }.minByOrNull { it.second }?.first
    }

    companion object {
        /** How far away you are, in half cubes. */
        const val DISTANCE = 6.0
    }
}

/** How the cube's turned over time: still, coasting after a flick, or turning to show a face. `duration` is how long till it's still. */
class CubeMotion private constructor(private val start: Double, val duration: Double, private val at: (Double) -> Turn) {
    fun turn(now: Double): Turn = at((now - start).coerceIn(0.0, duration))
    val end: Turn get() = at(duration)

    companion object {
        private const val DRAG = 3.5

        fun still(turn: Turn) = CubeMotion(0.0, 0.0) { turn }

        /** Carries on after a flick, `velocity` in radians a second across the screen. */
        fun coasting(from: Turn, velocity: Offset, start: Double): CubeMotion {
            val speed = min(velocity.getDistance(), 9f)
            if (speed <= 0.3f) return still(from)
            val axis = Vec3(velocity.y.toDouble(), velocity.x.toDouble(), 0.0)
            return CubeMotion(start, 1.6) { t -> Turn.by(speed / DRAG * (1 - exp(-DRAG * t)), axis) * from }
        }

        fun turning(from: Turn, to: Turn, start: Double) = CubeMotion(start, 0.55) { t ->
            val u = t / 0.55
            from.slerp(to, u * u * (3 - 2 * u))
        }

        /** `turn`, dragged across the screen by this many radians. */
        fun dragged(turn: Turn, by: Offset): Turn =
            if (by == Offset.Zero) turn else (Turn.by(by.getDistance().toDouble(), Vec3(by.y.toDouble(), by.x.toDouble(), 0.0)) * turn).normalized
    }
}
