package au.com.sharpblue.futz.core

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.lerp
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive

fun rgb(red: Double, green: Double, blue: Double) = Color(red.toFloat(), green.toFloat(), blue.toFloat())
fun Color.mix(other: Color, by: Float): Color = lerp(this, other, by.coerceIn(0f, 1f))
fun Color.a(alpha: Float): Color = copy(alpha = this.alpha * alpha.coerceIn(0f, 1f))
/** A colour, a little lighter at the top. */
val Color.gradient: Brush get() = Brush.verticalGradient(listOf(mix(Color.White, 0.18f), this))

fun vertical(from: Color, to: Color) = Brush.verticalGradient(listOf(from, to))
fun diagonal(from: Color, to: Color) = Brush.linearGradient(listOf(from, to))

/** Draws in dp rather than pixels. */
inline fun DrawScope.inDp(crossinline draw: DrawScope.() -> Unit) {
    val density = density
    withTransform({ scale(density, density, Offset.Zero) }) { draw() }
}

/** Text in the middle of `center`, `size` high in whatever units are being drawn in. */
fun DrawScope.text(
    measurer: TextMeasurer, text: String, center: Offset, size: Float, color: Color,
    family: FontFamily? = null, weight: FontWeight? = null, italic: Boolean = false,
) {
    val style = TextStyle(fontSize = size.toSp(), fontFamily = family, fontWeight = weight, fontStyle = if (italic) FontStyle.Italic else null)
    val laid = measurer.measure(text, style, softWrap = false, maxLines = 1)
    drawText(laid, color, Offset(center.x - laid.size.width / 2f, center.y - laid.size.height / 2f))
}

fun DrawScope.capsule(color: Color, center: Offset, size: Size) =
    drawRoundRect(color, Offset(center.x - size.width / 2, center.y - size.height / 2), size, CornerRadius(minOf(size.width, size.height) / 2))

fun DrawScope.oval(color: Color, center: Offset, size: Size) =
    drawOval(color, Offset(center.x - size.width / 2, center.y - size.height / 2), size)

/** A rectangle with one radius for the corners on the left (or top) and another for the rest. */
fun uneven(left: Float, top: Float, size: Size, topLeft: Float, topRight: Float, bottomRight: Float, bottomLeft: Float) = Path().apply {
    addRoundRect(RoundRect(left, top, left + size.width, top + size.height,
        CornerRadius(topLeft), CornerRadius(topRight), CornerRadius(bottomRight), CornerRadius(bottomLeft)))
}

/** A pointy-topped hexagon filling a rectangle (√3 wide to 2 tall makes it regular). */
fun hexagon(center: Offset, size: Size): Path = Path().apply {
    val (hw, hh) = size.width / 2 to size.height / 2
    moveTo(center.x, center.y - hh)
    lineTo(center.x + hw, center.y - hh / 2)
    lineTo(center.x + hw, center.y + hh / 2)
    lineTo(center.x, center.y + hh)
    lineTo(center.x - hw, center.y + hh / 2)
    lineTo(center.x - hw, center.y - hh / 2)
    close()
}

val HexagonShape: Shape = GenericShape { size, _ -> addPath(hexagon(Offset(size.width / 2, size.height / 2), size)) }

/**
 * The time, for moving a background along: embers, stars, bubbles. It's on all
 * the time you're playing, so it changes only `rate` times a second, or the
 * phone gets hot, and at the same moments for everything with the same rate.
 * It stops with animations off, and while the phone's to be spared. Read it as
 * you draw, so only the drawing's done again.
 */
@Composable
fun ambientClock(rate: Int, running: Boolean = true): State<Double> {
    val still = LocalReduceMotion.current
    val move = running && !still && !LocalResting.current
    val time = remember { mutableDoubleStateOf(if (still) 0.0 else now()) }
    LaunchedEffect(move, still) {
        if (still) time.doubleValue = 0.0
        while (move && isActive) {
            delay(untilNext(System.nanoTime(), rate))
            // No frames come while the app's out of sight, so nor do these.
            withFrameNanos { time.doubleValue = now() }
        }
    }
    return time
}

/** Milliseconds from `nanos` until the next moment something drawn `rate` times a second is due. */
fun untilNext(nanos: Long, rate: Int): Long {
    val step = 1_000_000_000L / rate
    return (step - nanos.mod(step)) / 1_000_000 + 1
}

/** The time, a frame at a time, while `running`. Read it as you draw, so only the drawing's done again. */
@Composable
fun frameClock(running: Boolean): State<Double> {
    val time = remember { mutableDoubleStateOf(now()) }
    LaunchedEffect(running) {
        time.doubleValue = now()
        while (running && isActive) withFrameNanos { time.doubleValue = now() }
    }
    return time
}
