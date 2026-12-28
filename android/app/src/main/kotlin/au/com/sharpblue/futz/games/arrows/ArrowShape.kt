package au.com.sharpblue.futz.games.arrows

import androidx.compose.ui.geometry.Offset
import kotlin.math.PI
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

/**
 * An arrow on a face, in squares from the face's top left corner. It moves
 * like a snake: the body follows the head, round its bends and over the
 * cube's edges.
 */
object ArrowShape {
    /** How far past the last empty square an arrow gets before it's touching the one in its way. */
    const val REACH = 0.4f
    /** How far through a miss it hits. */
    const val CONTACT = 0.3f
    /** How thick its body is. */
    const val THICKNESS = 0.22f

    /** How far along a miss is, from 0 out to 1 and back, with a judder. */
    fun bump(u: Float): Float {
        if (u < CONTACT) return (u / CONTACT).pow(2)
        val back = (u - CONTACT) / (1 - CONTACT)
        return (1 - back).pow(2) * (1 - 0.25f * sin(back * 4 * PI.toFloat()))
    }

    private class Stop(val face: Int, val at: Offset)

    /** What's to be seen of an arrow on a face: the line (or lines) down its middle, tail to head, and the corners of its head if that's there. */
    class Parts(val body: List<List<Offset>>, val tip: List<Offset>?)

    /**
     * As much of an arrow as is on `face`, `along` from where it was dealt.
     * Where it goes over an edge it's drawn a little past it, for clipping to
     * the face.
     */
    fun parts(arrow: CubeArrow, along: Float, face: Int): Parts {
        val ahead = Offset(arrow.heading[1].toFloat(), arrow.heading[0].toFloat())
        // Tail to head, and on in a straight line.
        val line = arrow.cells.reversed().map { Stop(it[0], Offset(it[2] + 0.5f, it[1] + 0.5f)) }.toMutableList()
        val head = along + line.size - 1
        repeat(ceil(along).toInt()) { line += Stop(line.last().face, line.last().at + ahead) }

        val body = mutableListOf<MutableList<Offset>>()
        var drawing = false
        for (i in 0 until line.size - 1) {
            val from = max(along - i, 0f)
            val to = min(head - 0.05f - i, 1f)
            val ends = if (to > from) stretch(line[i], line[i + 1], face) else null
            if (ends == null) {
                drawing = false
                continue
            }
            val (a, b) = ends
            if (!drawing) body += mutableListOf(a + (b - a) * from)
            body.last() += a + (b - a) * to
            drawing = true
        }
        if (arrow.face != face) return Parts(body, null)

        val c = line[arrow.cells.size - 1].at + ahead * along
        fun corner(forward: Float, side: Float) = Offset(c.x + ahead.x * forward - ahead.y * side, c.y + ahead.y * forward + ahead.x * side)
        return Parts(body, listOf(corner(0.4f, 0f), corner(-0.1f, 0.34f), corner(-0.1f, -0.34f)))
    }

    /** From one square's middle to the next's, as seen from `face`: if one of them's round the edge, as if the face carried on that far. */
    private fun stretch(a: Stop, b: Stop, face: Int): Pair<Offset, Offset>? {
        fun past(p: Offset, other: Int) = p + CubeFace.all[face].way(CubeFace.all[other])
        return when {
            a.face == face && b.face == face -> a.at to b.at
            a.face == face -> a.at to past(a.at, b.face)
            b.face == face -> past(b.at, a.face) to b.at
            else -> null
        }
    }
}
