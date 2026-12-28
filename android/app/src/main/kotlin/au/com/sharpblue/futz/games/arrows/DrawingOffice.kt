package au.com.sharpblue.futz.games.arrows

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*

/**
 * Arrows' look: a drawing office. A cube on blueprint paper, its arrows ruled
 * in coloured inks; a miss gets the red pencil.
 */
object DrawingOffice {
    val paper = rgb(0.07, 0.20, 0.42)
    val shade = rgb(0.04, 0.12, 0.29)
    val face = rgb(0.13, 0.33, 0.63)
    val line = rgb(0.87, 0.94, 1.00)
    val faint = rgb(0.66, 0.79, 0.95)
    val redPencil = rgb(1.00, 0.30, 0.27)
    val highlighter = rgb(1.00, 0.88, 0.35)

    /**
     * Only to tell neighbours apart (the engine picks, from as many as there
     * are here): an arrow's colour means nothing. (No reds: that's a miss.)
     */
    val inks = listOf(Color.White, rgb(1.00, 0.88, 0.40), rgb(0.49, 0.93, 0.96), rgb(0.62, 0.95, 0.62), rgb(1.00, 0.73, 0.45), rgb(0.84, 0.74, 1.00))

    fun ink(n: Int): Color = inks[n % inks.size]
}

/** Words lettered on the drawing. */
@Composable
fun Lettering(text: String, size: Number, color: Color = DrawingOffice.line, weight: FontWeight = FontWeight.SemiBold, modifier: Modifier = Modifier) =
    Txt(text, size, modifier, color, FontFamily.Monospace, weight, maxLines = 1)

/** Blueprint paper: fine squares, with every fifth line heavier. */
@Composable
private fun Blueprint() = Canvas(Modifier.fillMaxSize()) {
    drawRect(diagonal(DrawingOffice.paper, DrawingOffice.shade))
    val step = 16 * density
    fun ink(i: Int) = DrawingOffice.line.a(if (i % 5 == 0) 0.10f else 0.045f)
    for (i in 0..(size.width / step).toInt()) drawLine(ink(i), Offset(i * step, 0f), Offset(i * step, size.height), density)
    for (i in 0..(size.height / step).toInt()) drawLine(ink(i), Offset(0f, i * step), Offset(size.width, i * step), density)
}

@Composable
fun BlueprintScreen(title: String, onBack: () -> Unit, action: (@Composable () -> Unit)? = null, content: @Composable BoxScope.() -> Unit) =
    GameScreen(true, DrawingOffice.line, DrawingOffice.line, { Blueprint() }, onBack, { Lettering(title, 17) }, action = action, content = content)

/** A panel ruled on the drawing. */
fun Modifier.blueprintCard(highlighted: Boolean = false): Modifier =
    panel(DrawingOffice.shade.a(if (highlighted) 0.9f else 0.75f), DrawingOffice.line.a(if (highlighted) 0.8f else 0.3f), 6.dp)
