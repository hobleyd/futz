package au.com.sharpblue.futz.games.hexes

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import kotlin.math.max
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Hexes' look: a witch's night. Jewel-bright tiles on a honeycomb of dark
 * glass under a starry sky; ten of a colour and they fly off to join the stars.
 */
object NightSky {
    val midnight = rgb(0.05, 0.04, 0.16)
    val dusk = rgb(0.20, 0.10, 0.36)
    val horizon = rgb(0.42, 0.17, 0.45)
    val moon = rgb(1.00, 0.95, 0.80)
    val starlight = rgb(0.86, 0.82, 1.00)
    val mist = rgb(0.66, 0.62, 0.82)
    val glass = rgb(0.10, 0.08, 0.24)
}

/** Words from a book of spells. */
@Composable
fun Spell(text: String, size: Number, color: Color = NightSky.starlight, weight: FontWeight = FontWeight.SemiBold, italic: Boolean = false, modifier: Modifier = Modifier, shrink: Float? = null) =
    Txt(text, size, modifier, color, FontFamily.Serif, weight, italic, maxLines = 1, shrink = shrink)

/**
 * A colour of tile: a gem, with a name and a symbol, so tiles can be told
 * apart without telling colours apart. The engine numbers them 0–9.
 */
class Gem(val name: String, val symbol: ImageVector, val color: Color) {
    companion object {
        private val all = listOf(
            Gem("Ruby", Sym.heart, rgb(0.92, 0.16, 0.32)),
            Gem("Sapphire", Sym.drop, rgb(0.20, 0.44, 0.98)),
            Gem("Emerald", Sym.leaf, rgb(0.12, 0.76, 0.42)),
            Gem("Citrine", Sym.sun, rgb(1.00, 0.84, 0.22)),
            Gem("Amethyst", Sym.moon, rgb(0.64, 0.34, 0.95)),
            Gem("Amber", Sym.flame, rgb(1.00, 0.52, 0.10)),
            Gem("Turquoise", Sym.snowflake, rgb(0.10, 0.82, 0.86)),
            Gem("Rose Quartz", Sym.star, rgb(1.00, 0.52, 0.74)),
            Gem("Moonstone", Sym.sparkle, rgb(0.88, 0.90, 0.97)),
            Gem("Copper", Sym.bolt, rgb(0.70, 0.40, 0.22)),
        )

        fun of(n: Int): Gem = all[n.mod(all.size)]
    }
}

/**
 * One tile, seen as `outline` is (if not, from above and a little in front): a
 * faceted gem face about `center`, and its edge below. `radius` is centre to corner; `thickness` how much edge shows.
 * The edge is all that shows of a tile with others on it, so it's nearly as
 * bright as the face, with a dark line round it to part it from the next. The
 * top tile of a stack shows its gem's symbol.
 */
fun DrawScope.hexTile(colour: Int, center: Offset, radius: Float, thickness: Float, symbol: Boolean = false, alpha: Float = 1f, outline: HexOutline = HexOutline.home) {
    val gem = Gem.of(colour)
    val line = Stroke(max(1f, radius * 0.055f), join = StrokeJoin.Round)
    val down = Offset(0f, thickness)
    // The sides that show, darker the more they face right, away from the light.
    for ((i, right) in outline.front) {
        val (a, b) = outline.corner(i, center, radius) to outline.corner(i + 1, center, radius)
        drawPath(polygon(listOf(a, b, b + down, a + down)), gem.color.mix(Color.Black, 0.17f + 0.14f * right), alpha)
    }
    // A dark line round them, which the face covers the top of.
    val edge = Path().apply {
        val (first, last) = outline.corner(outline.front.first().first, center, radius) to outline.corner(outline.front.last().first + 1, center, radius)
        addPath(outline.rim(center + down, radius))
        moveTo(first.x, first.y)
        lineTo(first.x, first.y + thickness)
        moveTo(last.x, last.y)
        lineTo(last.x, last.y + thickness)
    }
    drawPath(edge, gem.color.mix(Color.Black, 0.72f), alpha, line)
    val corner = Offset(radius * sqrt(3f) / 2, radius * outline.depth)
    drawPath(outline.path(center, radius), Brush.linearGradient(listOf(gem.color.mix(Color.White, 0.35f), gem.color, gem.color.mix(Color.Black, 0.2f)), center - corner, center + corner), alpha)
    drawPath(outline.path(center, radius * 0.79f), Color.White.a(0.45f), alpha, Stroke(max(0.75f, radius * 0.05f)))
    // The front of the face, where the light catches it.
    drawPath(outline.rim(center, radius), gem.color.mix(Color.White, 0.55f), alpha, Stroke(max(0.75f, radius * 0.045f), join = StrokeJoin.Round))
    // The symbol lies on the face, but stays the right way up.
    if (symbol) withTransform({ scale(1f, outline.depth / HexSpin.SQUASH, center) }) {
        icon(gem.symbol, center + Offset(0f, 1f), radius * 0.84f, Color.Black.a(0.3f * alpha))
        icon(gem.symbol, center, radius * 0.84f, Color.White.a(0.85f * alpha))
    }
}

private fun polygon(points: List<Offset>) = Path().apply {
    points.forEachIndexed { i, p -> if (i == 0) moveTo(p.x, p.y) else lineTo(p.x, p.y) }
    close()
}

/**
 * The night: deep blue overhead, plum at the horizon, a moon, and stars that
 * twinkle (holding still with animations off).
 */
@Composable
private fun NightSkyBackground() {
    // They twinkle slowly, so it doesn't take many.
    val time by ambientClock(8)
    Canvas(Modifier.fillMaxSize()) {
        drawRect(Brush.verticalGradient(listOf(NightSky.midnight, NightSky.dusk, NightSky.horizon)))
        val t = time
        val (w, h) = size.width / density to size.height / density
        inDp {
            // Clear of the title and the score: between them and the board.
            val moon = Offset(w - 44, h * 0.27f)
            drawCircle(Brush.radialGradient(0f to NightSky.moon.a(0.5f), 0.4f to NightSky.moon.a(0.3f), 1f to Color.Transparent, center = moon, radius = 44f), 44f, moon)
            drawCircle(NightSky.moon.a(0.9f), 18f, moon)
            // Stars from a fixed seed, so the sky's the same every visit; more
            // and brighter higher up.
            val rng = Lcg(0x5EA50F57A5)
            repeat(90) {
                val x = rng.next() * w
                val y = rng.next().pow(1.6) * h
                val r = 0.4 + rng.next() * 1.3
                val phase = rng.next() * 6.28
                val speed = 0.6 + rng.next() * 1.6
                val twinkle = 0.55 + 0.45 * sin(t * speed + phase)
                drawCircle(NightSky.starlight.a((0.85 * twinkle * (1 - y / h * 0.8)).toFloat()), r.toFloat(), Offset(x.toFloat(), y.toFloat()))
            }
        }
    }
}

@Composable
fun NightScreen(title: String, onBack: () -> Unit, menu: List<MenuItem> = emptyList(), content: @Composable BoxScope.() -> Unit) =
    GameScreen(true, NightSky.starlight, NightSky.starlight, { NightSkyBackground() }, onBack, { Spell(title, 19, italic = true) }, menu, content = content)

/** A pane of dark glass. */
fun Modifier.nightCard(highlighted: Boolean = false): Modifier = panel(NightSky.glass.a(0.7f), NightSky.starlight.a(if (highlighted) 0.6f else 0.18f), 16.dp)
