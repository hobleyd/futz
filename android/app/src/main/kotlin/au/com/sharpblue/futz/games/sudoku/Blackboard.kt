package au.com.sharpblue.futz.games.sudoku

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import kotlin.math.cos
import kotlin.math.sin

/**
 * Sudoku's look: a professor's blackboard. Slate, chalk in a few colours,
 * famous equations half rubbed out behind the work, and hints on sticky notes.
 */
object Chalk {
    val slate = rgb(0.13, 0.19, 0.17)
    val deepSlate = rgb(0.08, 0.12, 0.11)
    val white = rgb(0.95, 0.94, 0.89)
    val yellow = rgb(0.98, 0.88, 0.45)
    val blue = rgb(0.58, 0.82, 0.99)
    val orange = rgb(0.99, 0.70, 0.40)
    val green = rgb(0.62, 0.93, 0.62)
    val red = rgb(1.00, 0.47, 0.45)
    val ink = rgb(0.13, 0.14, 0.22)
    val note = rgb(0.99, 0.91, 0.47)
    val pinkNote = rgb(0.99, 0.74, 0.80)
}

/** Words in chalk. */
@Composable
fun Chalked(text: String, size: Number, color: Color = Chalk.white, weight: FontWeight = FontWeight.Normal, modifier: Modifier = Modifier, tracking: Number = 0, maxLines: Int = Int.MAX_VALUE) =
    Txt(text, size, modifier, color, Fonts.blackboard, weight, tracking = tracking, maxLines = maxLines)

private class Scribble(val text: String, val x: Float, val y: Float, val turn: Float, val size: Float)

private val scribbles = listOf(
    Scribble("E = mc²", 0.70f, 0.10f, -6f, 30f),
    Scribble("e^iπ + 1 = 0", 0.20f, 0.22f, 4f, 22f),
    Scribble("∇ · E = ρ / ε₀", 0.78f, 0.36f, -3f, 20f),
    Scribble("Σ 1/n² = π²/6", 0.18f, 0.50f, 7f, 22f),
    Scribble("a² + b² = c²", 0.74f, 0.62f, -8f, 24f),
    Scribble("∫ e^−x² dx = √π", 0.26f, 0.76f, 3f, 20f),
    Scribble("Gμν + Λgμν = 8πG Tμν", 0.60f, 0.88f, -2f, 17f),
    Scribble("iħ ∂ψ/∂t = Ĥψ", 0.30f, 0.95f, 5f, 19f),
    Scribble("1 + 2 + … + 9 = 45", 0.55f, 0.04f, 2f, 17f),
)

/** Slate, smudges of old chalk, and the great equations of whoever lectured here last, nearly rubbed out. */
@Composable
fun BlackboardBackground() {
    val measurer = rememberTextMeasurer(16)
    Canvas(Modifier.fillMaxSize()) {
        drawRect(vertical(Chalk.slate, Chalk.deepSlate))
        // Where the eraser's been.
        for (i in 0..3) {
            val at = Offset(size.width * (0.3f + 0.15f * i), size.height * (0.18f + 0.22f * i))
            val (w, h) = size.width * 0.5f to 70 * density
            rotate(i * 9f - 12, at) {
                scale(1f, h / w, at) { drawCircle(Brush.radialGradient(listOf(Chalk.white.a(0.045f), Chalk.white.a(0.03f), Color.Transparent), at, w), w, at) }
            }
        }
        for (s in scribbles) {
            val at = Offset(size.width * s.x, size.height * s.y)
            rotate(s.turn, at) { text(measurer, s.text, at, s.size * density, Chalk.white.a(0.075f), Fonts.blackboard, FontWeight.Light) }
        }
    }
}

private inline fun DrawScope.scale(x: Float, y: Float, pivot: Offset, crossinline draw: DrawScope.() -> Unit) {
    drawContext.canvas.save()
    drawContext.transform.scale(x, y, pivot)
    draw()
    drawContext.canvas.restore()
}

/** A Sudoku screen: a blackboard behind it, and chalk-coloured text. */
@Composable
fun BlackboardScreen(
    title: @Composable () -> Unit, onBack: () -> Unit, menu: List<MenuItem> = emptyList(), action: (@Composable () -> Unit)? = null,
    content: @Composable BoxScope.() -> Unit,
) = GameScreen(true, Chalk.white, Chalk.yellow, { BlackboardBackground() }, onBack, title, menu, action, content)

/** A line drawn in chalk: solid, with a grainy halo. */
fun DrawScope.chalkStroke(path: Path, color: Color = Chalk.white, width: Float) {
    drawPath(path, color.a(0.85f), style = Stroke(width, cap = StrokeCap.Round))
    val grain = PathEffect.dashPathEffect(floatArrayOf(0.8f * density, 1.7f * density))
    drawPath(path, color.a(0.25f), style = Stroke(width * 2.2f, cap = StrokeCap.Round, pathEffect = grain))
}

/** The board's lines as drawn by hand: each wobbles a little, the same way every time. The boxes' and the border if `thick`, else the rest. */
fun DrawScope.chalkGrid(thick: Boolean): Path = Path().apply {
    val unit = size.width / 9
    for (i in 0..9) {
        if ((i % 3 == 0) != thick) continue
        val at = i * unit
        val wobble = (if (thick) 1.6f else 0.8f) * density
        val a = wobble * sin(i * 2.3f + 0.7f)
        val b = wobble * cos(i * 1.7f + 0.2f)
        // Down, then across, each through a slightly-off middle.
        moveTo(at + a, -density)
        quadraticTo(at + b * 1.5f, size.height / 2, at - b, size.height + density)
        moveTo(-density, at - a)
        quadraticTo(size.width / 2, at - b * 1.5f, size.width + density, at + b)
    }
}

/** Chalk on slate, outlined, or filled if it's the main one. */
@Composable
fun ChalkButton(text: String, modifier: Modifier = Modifier, prominent: Boolean = true, onClick: () -> Unit) {
    val shape = RoundedCornerShape(10.dp)
    Box(modifier.press(scale = 0.95f, onClick = onClick)
        .background(if (prominent) Chalk.yellow.a(0.9f) else Chalk.white.a(0.06f), shape)
        .border(1.2.dp, if (prominent) Color.Transparent else Chalk.white.a(0.5f), shape)
        .padding(horizontal = 16.dp, vertical = 9.dp)) {
        Chalked(text, 17, if (prominent) Chalk.deepSlate else Chalk.white, FontWeight.Bold, maxLines = 1)
    }
}

/** A key or button over a word, on the board. */
@Composable
fun RowScope.ChalkControl(title: String, icon: ImageVector, enabled: Boolean = true, tint: Color = Chalk.white, onClick: () -> Unit) =
    Column(Modifier.weight(1f).press(enabled, onClick = onClick).alpha(if (enabled) 1f else 0.35f).padding(vertical = 4.dp),
        Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) {
        Ic(icon, 26, tint)
        Chalked(title, 12, tint, maxLines = 1)
    }

/** A sticky note, taped to the board. */
@Composable
fun StickyNote(color: Color = Chalk.note, tilt: Float = -1.2f, content: @Composable ColumnScope.() -> Unit) =
    CompositionLocalProvider(LocalContentColor provides Chalk.ink) {
        Column(Modifier.fillMaxWidth().rotate(tilt).glow(RectangleShape, Color.Black.a(0.45f), 5.dp, 4.dp).background(color)
            .drawWithContent {
                val curl = 18 * density
                drawRect(Brush.verticalGradient(listOf(Color.Transparent, Color.Black.a(0.08f)), size.height - curl, size.height), Offset(0f, size.height - curl))
                drawContent()
                rotate(-3f, Offset(size.width / 2, 0f)) {
                    val tape = Size(70 * density, 18 * density)
                    drawRect(Color.White.a(0.45f), Offset((size.width - tape.width) / 2, -tape.height / 2), tape)
                }
            }.padding(14.dp), Arrangement.spacedBy(6.dp), content = content)
    }

/** The ledge under the board: chalk, and the eraser. */
@Composable
fun ChalkTray() = Canvas(Modifier.fillMaxWidth().height(20.dp)) {
    val (w, h) = size.width / density to size.height / density
    inDp {
        drawRoundRect(Color.Black.a(0.3f), Offset(0f, h - 7), Size(w, 9f), CornerRadius(3f))
        drawRoundRect(Brush.verticalGradient(listOf(rgb(0.55, 0.38, 0.22), rgb(0.35, 0.22, 0.12)), h - 9, h), Offset(0f, h - 9), Size(w, 9f), CornerRadius(2f))
        val left = (w - 210) / 2
        fun stick(color: Color, x: Float, length: Float, turn: Float) {
            val at = Offset(left + x + length / 2, h - 12)
            rotate(turn, at) { capsule(color, at, Size(length, 6f)) }
        }
        stick(Chalk.white, 0f, 34f, 0f)
        stick(Chalk.yellow, 44f, 22f, -4f)
        stick(Chalk.blue, 76f, 28f, 3f)
        // The eraser: felt under wood.
        drawRoundRect(rgb(0.62, 0.45, 0.28), Offset(left + 164, h - 21), Size(46f, 7f), CornerRadius(2f))
        drawRect(rgb(0.30, 0.30, 0.32), Offset(left + 164, h - 14), Size(46f, 5f))
    }
}
