package au.com.sharpblue.futz.games.hexes

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.asin
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Which way you're looking at the board, in radians: how far it's been spun
 * round, and how far over it's tilted, from nearly side on to straight above.
 * It can't be turned over: there's nothing underneath.
 */
data class HexSpin(val yaw: Float = 0f, val tilt: Float = HOME_TILT) {
    /** Dragged across the screen by this many radians: the front of the board follows the finger. */
    fun dragged(by: Offset) = HexSpin(yaw - by.x, (tilt + by.y).coerceIn(LOWEST, PI.toFloat() / 2))

    /** The same view, with no more than half a turn to undo to get back. */
    val nearest: HexSpin get() = copy(yaw = yaw - 2 * PI.toFloat() * Math.round(yaw / (2 * PI.toFloat())))

    /** `t` of the way back to how the board's dealt. */
    fun home(t: Float) = HexSpin(yaw * (1 - t), tilt + (HOME_TILT - tilt) * t)

    val isHome: Boolean get() = abs(nearest.yaw) < 0.01f && abs(tilt - HOME_TILT) < 0.01f

    companion object {
        /** How much closer rows are, as the board's dealt, than they'd be seen from straight above. */
        const val SQUASH = 0.82f
        val HOME_TILT = asin(SQUASH)
        const val LOWEST = 0.3f
    }
}

/** A hexagon lying flat on the board, as it's seen, its corners in order. */
class HexOutline(spin: HexSpin = HexSpin()) {
    private val turn = List(6) { i -> (PI / 6 + i * PI / 3).toFloat() + spin.yaw }
    /** How much closer rows are than from straight above. */
    val depth = sin(spin.tilt)
    /** Each corner, for a hexagon of radius 1 about nothing. */
    val corners = turn.map { Offset(cos(it), sin(it) * depth) }
    /** Which way each edge faces, from corner `i` to the next: x across, y towards you. */
    private val faces = turn.map { Offset(cos(it + PI.toFloat() / 6), sin(it + PI.toFloat() / 6)) }

    /** The edges whose sides can be seen, from left to right or right to left, and how far each faces right. */
    val front: List<Pair<Int, Float>> = run {
        val seen = (0 until 6).filter { faces[it].y > 0.001f }
        val first = seen.first { (it + 5) % 6 !in seen }
        List(seen.size) { (first + it) % 6 }.map { it to faces[it].x }
    }

    fun corner(i: Int, center: Offset, radius: Float) = center + corners[i % 6] * radius

    fun path(center: Offset, radius: Float) = Path().apply {
        for (i in 0 until 6) corner(i, center, radius).let { if (i == 0) moveTo(it.x, it.y) else lineTo(it.x, it.y) }
        close()
    }

    /** Along the edges nearest you. */
    fun rim(center: Offset, radius: Float) = Path().apply {
        corner(front.first().first, center, radius).let { moveTo(it.x, it.y) }
        for ((i) in front) corner(i + 1, center, radius).let { lineTo(it.x, it.y) }
    }

    companion object {
        /** As the board's dealt. */
        val home = HexOutline()
    }
}

/**
 * Where each cell and tile goes, in dp: pointy-topped hexagons on a flat
 * board, rows half a cell apart, seen from wherever `spin` says, with room
 * above the top row for its stacks.
 */
class HexLayout(private val cells: List<List<Int>>, private val radius: Int, private val width: Float, private val height: Float, spin: HexSpin = HexSpin()) {
    /** Centre to corner of a cell: the same however it's turned. */
    val hex: Float = max(1f, min(width / ((2 * radius + 1) * sqrt(3f)), height / ((3 * radius + 2) * HexSpin.SQUASH + HEADROOM)))

    /** A tile's radius: a little inside its cell. */
    val tile = hex * 0.88f
    val outline = HexOutline(spin)
    /** How much of anything's height shows: 1 as the board's dealt, 0 from straight above. */
    val upright = cos(spin.tilt) / cos(HexSpin.HOME_TILT)
    /** How much of a tile's edge shows, and how far each tile sits above the one below. */
    val thickness = hex * 0.25f * upright

    private val across = cos(spin.yaw)
    private val round = sin(spin.yaw)

    /** The same board, seen from somewhere else. */
    fun seen(spin: HexSpin) = HexLayout(cells, radius, width, height, spin)

    /** A cell's place once it's spun, in `hex`es from the middle: x across, y towards you. */
    private fun place(i: Int): Offset {
        val (q, r) = cells[i]
        val (x, y) = sqrt(3f) * (q + r / 2f) to 1.5f * r
        return Offset(x * across - y * round, x * round + y * across)
    }

    fun center(i: Int): Offset {
        val at = place(i)
        return Offset(width / 2 + hex * at.x, height / 2 + hex * (at.y * outline.depth + HEADROOM / 2 * upright))
    }

    /** Where the top of the `up`th tile of a cell's stack goes (0 at the bottom). */
    fun spot(cell: Int, up: Int): Offset = center(cell) - Offset(0f, thickness * (up + 1))

    /** The cells, farthest from you first: the order to draw them in. */
    val order: List<Int> = cells.indices.sortedBy { place(it).y }

    /** The cell under a point: the nearest stack there, or else the bare cell. `heights` is how many tiles are on each. */
    fun cell(point: Offset, heights: List<Int>): Int? =
        order.lastOrNull { i -> heights[i] > 0 && (0..heights[i] * 2).any { within(point, center(i) - Offset(0f, thickness * it / 2), tile) } }
            ?: order.lastOrNull { within(point, center(it), hex) }

    private fun within(point: Offset, center: Offset, radius: Float): Boolean {
        // Back flat on the board, and unspun.
        val (x, y) = (point.x - center.x) / radius to (point.y - center.y) / radius / outline.depth
        val (a, b) = abs(x * across + y * round) to abs(y * across - x * round)
        return a <= sqrt(3f) / 2 && b + a / sqrt(3f) <= 1
    }

    companion object {
        /** Room above the board for stacks, in cells. */
        private const val HEADROOM = 2f
    }
}
