package au.com.sharpblue.futz.games.bus

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.max

/**
 * Bus Stop's look: a wet-weather high street. Paving, asphalt with painted
 * bays, and signs like a destination blind.
 */
object Street {
    val ink = rgb(0.13, 0.14, 0.18)
    val paving = rgb(0.86, 0.85, 0.82)
    val pavingDark = rgb(0.76, 0.75, 0.72)
    val asphalt = rgb(0.27, 0.28, 0.32)
    val depot = rgb(0.40, 0.42, 0.46)
    val paint = rgb(0.98, 0.84, 0.30)
    val blind = rgb(0.09, 0.09, 0.10)
    val card = rgb(0.98, 0.98, 0.96)
}

/**
 * The colours of the buses and the outfits: a name and a symbol each, so they
 * can be told apart without telling colours apart. The engine numbers them
 * 0–7. `ink` is for the symbol on it: white, or dark on a bright one.
 */
class Livery(val name: String, val symbol: ImageVector, val color: Color, val ink: Color = Color.White) {
    companion object {
        val all = listOf(
            Livery("Red", Sym.heart, rgb(0.84, 0.14, 0.16)),
            Livery("Blue", Sym.drop, rgb(0.13, 0.36, 0.84)),
            Livery("Yellow", Sym.sun, rgb(0.99, 0.82, 0.10), Street.ink),
            Livery("Green", Sym.leaf, rgb(0.10, 0.52, 0.26)),
            Livery("Purple", Sym.moon, rgb(0.47, 0.22, 0.68)),
            Livery("Orange", Sym.flame, rgb(0.98, 0.50, 0.08), Street.ink),
            Livery("Pink", Sym.star, rgb(0.98, 0.56, 0.75), Street.ink),
            Livery("Turquoise", Sym.snowflake, rgb(0.20, 0.78, 0.80), Street.ink),
        )

        fun of(n: Int): Livery = all[n.mod(all.size)]
    }
}

/** Words on a sign. */
@Composable
fun Sign(text: String, size: Number, color: Color = Street.ink, modifier: Modifier = Modifier, shrink: Float? = null) =
    Txt(text, size, modifier, color, Fonts.signs, FontWeight.Bold, maxLines = 1, shrink = shrink)

private val hair = listOf(rgb(0.14, 0.10, 0.09), rgb(0.42, 0.25, 0.13), rgb(0.86, 0.68, 0.36), rgb(0.66, 0.66, 0.68), rgb(0.62, 0.27, 0.12))
private val skin = listOf(rgb(0.99, 0.86, 0.75), rgb(0.91, 0.72, 0.55), rgb(0.72, 0.50, 0.34), rgb(0.45, 0.29, 0.19))

/**
 * A bus from above, facing right, in dp, its middle at `c`: a glass roof over
 * each seat, showing who's aboard (part of one, as they get on), and its
 * symbol up by the driver, kept upright however it's turned (`heading`).
 * `blocked` is how much darker it is, for being stuck behind another.
 */
fun DrawScope.busFigure(c: Offset, colour: Int, aboard: Float, seats: Int, heading: Float, braking: Boolean, indicating: Boolean, blocked: Float) {
    val livery = Livery.of(colour)
    val left = c.x - BusSize.LENGTH / 2
    val top = c.y - BusSize.WIDTH / 2
    // Mirrors, out in front.
    for (side in listOf(-1, 1)) capsule(Street.blind, c + Offset(48f, side * 25f), Size(5f, 9f))
    val body = uneven(left, top, Size(BusSize.LENGTH, BusSize.WIDTH), 6f, 13f, 13f, 6f)
    drawPath(body, Brush.verticalGradient(listOf(livery.color.mix(Color.White, 0.16f), livery.color, livery.color.mix(Color.Black, 0.14f)), top, top + BusSize.WIDTH))
    drawPath(body, livery.color.mix(Color.Black, 0.4f), style = Stroke(1.2f))
    // The windscreen
    val screen = c + Offset(42.5f, -19f)
    drawPath(uneven(screen.x, screen.y, Size(11f, 38f), 3f, 9f, 9f, 3f), Brush.linearGradient(listOf(rgb(0.80, 0.92, 0.98), rgb(0.45, 0.60, 0.72)), screen, screen + Offset(11f, 38f)))
    val gap = 2.5f
    val pane = Size((70 - gap * (seats - 1)) / seats, 32f)
    for (seat in 0 until seats) {
        val at = c + Offset(-53 + seat * (pane.width + gap), -16f)
        val taken = (aboard - seat).coerceIn(0f, 1f)
        drawRoundRect(rgb(0.20, 0.25, 0.32).mix(rgb(1.0, 0.95, 0.80), taken), at, pane, CornerRadius(4f))
        if (taken <= 0) continue
        // Shoulders and the top of a head
        val middle = at + Offset(pane.width / 2, pane.height / 2)
        capsule(livery.color.mix(Color.Black, 0.35f).a(taken), middle, Size(9.8f, 23.8f) * taken)
        capsule(livery.color.a(taken), middle, Size(8.2f, 22.2f) * taken)
        drawCircle(hair[(seat * 2 + colour) % hair.size].a(taken), 6 * taken, middle)
    }
    val symbol = c + Offset(29.5f, 0f)
    rotate(-heading * 180 / PI.toFloat(), symbol) { icon(livery.symbol, symbol, 23f, livery.ink) }
    for (side in listOf(-1, 1)) {
        capsule(rgb(1.0, 0.96, 0.75), c + Offset(55f, side * 14f), Size(4f, 8f))
        val tail = c + Offset(-56f, side * 14f)
        if (braking) drawCircle(Brush.radialGradient(listOf(Color.Red.a(0.7f), Color.Transparent), tail, 11f), 11f, tail)
        capsule(if (braking) rgb(1.0, 0.18, 0.12) else rgb(0.45, 0.05, 0.05), tail, Size(4f, 9f))
        if (indicating) for (end in listOf(-1, 1)) drawCircle(rgb(1.0, 0.68, 0.1), 3.5f, c + Offset(end * 52f, side * 21f))
    }
    if (blocked > 0) drawPath(body, Color.Black.a(0.2f * blocked))
}

/**
 * Someone in the queue, dressed head to toe in one colour, with its symbol on
 * their chest: 26 by 42 dp, from `o`. Their hair and skin come from `id`, so
 * they stay the same. `swing` is for mid-step: which foot's up, and how far,
 * -1 to 1. Both are down at 0.
 */
fun DrawScope.personFigure(id: Int, colour: Int, o: Offset = Offset.Zero, swing: Float = 0f) {
    val livery = Livery.of(colour)
    val dark = livery.color.mix(Color.Black, 0.28f)
    val x = o.x + PersonSize.WIDTH / 2
    oval(Color.Black.a(0.16f), Offset(x, o.y + 40.5f), Size(22f, 5f))
    // Trousers
    for (side in listOf(-1, 1)) capsule(dark, Offset(x + side * 4, o.y + 33.5f - 4 * max(0f, -side * swing)), Size(6f, 15f))
    // Up on each step, and leaning over the foot that's down.
    translate(0f, -1.5f * abs(swing)) {
        rotate(3 * swing, Offset(x, o.y + PersonSize.HEIGHT)) { personTop(id, livery, dark, x, o) }
    }
}

/** From the coat up, around `x`. */
private fun DrawScope.personTop(id: Int, livery: Livery, dark: Color, x: Float, o: Offset) {
    val mix = id * 7 + 3
    val hatted = mix % 4 == 0
    val coat = uneven(x - 11, o.y + 13, Size(22f, 19f), 9f, 9f, 4f, 4f)
    drawPath(coat, livery.color)
    drawPath(coat, dark, style = Stroke(0.8f))
    icon(livery.symbol, Offset(x, o.y + 23), 13f, livery.ink)
    // Head: hair (or a hat to match) behind the face
    drawCircle(if (hatted) dark else hair[mix % hair.size], 7.5f, Offset(x, o.y + 7.5f))
    drawCircle(skin[(id / 2 * 5 + id) % skin.size], 6f, Offset(x, o.y + 9))
    if (hatted) capsule(dark, Offset(x, o.y + 4.75f), Size(18f, 3.5f))
}

object PersonSize {
    const val WIDTH = 26f
    const val HEIGHT = 42f
}

/** A line on a bus's destination blind: pale yellow on black. */
@Composable
fun BlindText(text: String, size: Int = 22, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(6.dp)
    Box(modifier.background(Street.blind, shape).border(1.dp, Color.White.a(0.18f), shape).padding(horizontal = (size * 0.6f).dp, vertical = (size * 0.25f).dp),
        androidx.compose.ui.Alignment.Center) { Sign(text, size, Street.paint, shrink = 0.6f) }
}

/** Paving slabs. */
@Composable
private fun Paving() = Canvas(Modifier.fillMaxSize()) {
    drawRect(Street.paving)
    val (w, h) = 64 * density to 40 * density
    val joint = Street.pavingDark.a(0.7f)
    for (row in 0..(size.height / h).toInt()) {
        drawLine(joint, Offset(0f, row * h), Offset(size.width, row * h), density)
        var x = if (row % 2 == 0) 0f else w / 2
        while (x < size.width) {
            drawLine(joint, Offset(x, row * h), Offset(x, (row + 1) * h), density)
            x += w
        }
    }
}

/** The high street: light, on paving, with a title bar to suit. */
@Composable
fun StreetScreen(onBack: () -> Unit, menu: List<MenuItem> = emptyList(), title: String = "Bus Stop", content: @Composable BoxScope.() -> Unit) =
    GameScreen(false, Street.ink, Livery.of(0).color, { Paving() }, onBack, { Sign(title, 20) }, menu, content = content)

/** A timetable card. */
fun Modifier.streetCard(highlighted: Boolean = false): Modifier {
    val shape = RoundedCornerShape(12.dp)
    return glow(shape, Color.Black.a(0.12f), 4.dp, 2.dp).background(Street.card, shape)
        .border(if (highlighted) 2.dp else 1.dp, if (highlighted) Livery.of(0).color else Street.ink.a(0.18f), shape).padding(14.dp)
}
