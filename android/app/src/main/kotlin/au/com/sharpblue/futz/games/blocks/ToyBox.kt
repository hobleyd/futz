package au.com.sharpblue.futz.games.blocks

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import kotlin.math.max

/**
 * Toy Blocks' look: painted wooden toy blocks on a maple tray, on the
 * playroom table. A colour for each kind of piece.
 */
object ToyBox {
    /**
     * I, O, T, S, Z, J, L, then the corner, the lines of five, three and two,
     * the diagonal pair, the big square and the big corner.
     */
    val paint = listOf(
        rgb(0.25, 0.66, 0.93), // sky blue
        rgb(1.00, 0.80, 0.20), // sunflower
        rgb(0.62, 0.38, 0.85), // grape
        rgb(0.36, 0.76, 0.36), // apple green
        rgb(0.93, 0.30, 0.27), // tomato
        rgb(0.22, 0.38, 0.82), // navy
        rgb(1.00, 0.55, 0.18), // tangerine
        rgb(0.95, 0.45, 0.66), // rose
        rgb(0.13, 0.68, 0.64), // teal
        rgb(0.68, 0.84, 0.24), // lime
        rgb(0.47, 0.54, 0.62), // slate
        rgb(0.80, 0.60, 0.36), // bare wood
        rgb(0.62, 0.16, 0.24), // cherry
        rgb(0.17, 0.46, 0.30), // forest green
    )

    fun paint(kind: Int): Color = paint[kind.mod(paint.size)]

    val maple = rgb(0.93, 0.80, 0.60)
    val mapleDark = rgb(0.78, 0.60, 0.40)
    val well = rgb(0.70, 0.52, 0.34)
    val walnut = rgb(0.36, 0.22, 0.13)
    val ink = rgb(0.28, 0.17, 0.10)
    val cream = rgb(1.00, 0.97, 0.90)
}

/** Words on the toy box: big, round and friendly. */
@Composable
fun Toy(text: String, size: Number, color: Color = ToyBox.ink, weight: FontWeight = FontWeight.ExtraBold, modifier: Modifier = Modifier) =
    Txt(text, size, modifier, color, Fonts.rounded, weight, maxLines = 1)

/** One painted wooden block: lit from the top left, a darker edge below. Brighter if it's `glowing`. */
fun DrawScope.toyBlock(kind: Int, at: Offset, size: Float, alpha: Float = 1f, scale: Float = 1f, glowing: Float = 0f) {
    val color = ToyBox.paint(kind)
    val side = size * scale
    val o = at + Offset((size - side) / 2, (size - side) / 2)
    val corner = CornerRadius(side * 0.2f)
    val box = Size(side, side)
    drawRoundRect(ToyBox.ink.a(0.22f * alpha), o + Offset(0f, side * 0.07f), box, corner)
    drawRoundRect(Brush.linearGradient(listOf(color.mix(Color.White, 0.25f), color, color.mix(Color.Black, 0.18f)), o, o + Offset(side, side)), o, box, corner, alpha = alpha)
    val inset = side * 0.12f
    drawRoundRect(Color.White.a(0.35f * alpha), o + Offset(inset, inset), Size(side - inset * 2, side - inset * 2), CornerRadius(side * 0.14f), Stroke(max(density, side * 0.06f)))
    drawRoundRect(color.mix(Color.Black, 0.35f).a(alpha), o, box, corner, Stroke(max(0.5f * density, side * 0.03f)))
    if (glowing > 0) drawRoundRect(Color.White.a(0.25f * glowing * alpha), o, box, corner)
}

/** A piece: its blocks laid out `cell` pixels apart, `gap` between them. */
fun DrawScope.toyPiece(shape: BlocksShape, at: Offset, cell: Float, gap: Float, alpha: Float = 1f) {
    for ((r, c) in shape.cells) toyBlock(shape.kind, at + Offset(c * cell + gap / 2, r * cell + gap / 2), cell - gap, alpha)
}

/** A piece, `cell` dp a block. */
@Composable
fun ToyPiece(shape: BlocksShape, cell: Float, gap: Float, modifier: Modifier = Modifier) =
    Canvas(modifier.size((shape.cols * cell).dp, (shape.rows * cell).dp)) { toyPiece(shape, Offset.Zero, cell * density, gap * density) }

/** The playroom table: warm oak with a faint grain. */
@Composable
private fun ToyTable() = Canvas(Modifier.fillMaxSize()) {
    drawRect(vertical(rgb(0.98, 0.93, 0.84), rgb(0.93, 0.84, 0.70)))
    val rng = Lcg(0xB10C)
    repeat(60) {
        val seed = rng.step()
        val y = (seed ushr 40 and 0xFFFF) / 65535f * size.height
        val wave = ((seed ushr 20 and 0xFF) / 255f * 6 + 2) * density
        val grain = Path().apply {
            moveTo(0f, y)
            cubicTo(size.width * 0.3f, y - wave, size.width * 0.7f, y + wave * 2, size.width, y + wave)
        }
        drawPath(grain, ToyBox.mapleDark.a(0.12f), style = Stroke(density))
    }
}

/** The playroom: light, on the table, with a title bar to suit. */
@Composable
fun ToyScreen(onBack: () -> Unit, menu: List<MenuItem> = emptyList(), title: String = "Toy Blocks", content: @Composable BoxScope.() -> Unit) =
    GameScreen(false, ToyBox.ink, ToyBox.paint(4), { ToyTable() }, onBack, { Toy(title, 19) }, menu, content = content)

/** A maple card with a soft shadow. */
fun Modifier.toyCard(highlighted: Boolean = false): Modifier {
    val shape = RoundedCornerShape(16.dp)
    return glow(shape, ToyBox.ink.a(0.12f), 4.dp, 2.dp).background(ToyBox.cream, shape)
        .border(if (highlighted) 2.dp else 1.dp, if (highlighted) ToyBox.paint(6) else ToyBox.mapleDark.a(0.4f), shape).padding(14.dp)
}
