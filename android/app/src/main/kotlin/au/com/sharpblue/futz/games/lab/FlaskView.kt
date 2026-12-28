package au.com.sharpblue.futz.games.lab

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/** Where a flask's parts are, in its own space. */
private class Glass(size: Size, capacity: Int) {
    val w = size.width
    val h = size.height
    val rim = w * 0.16f
    val wall = max(w * 0.07f, 2f)
    val inner = w - wall * 2
    val layer = (h - rim - w * 0.32f - wall) / capacity
    /** A tube: straight sides and a round bottom. */
    val tube = uneven(0f, rim / 2, Size(w, h - rim / 2), 1.5f, 1.5f, w / 2, w / 2)
    val inside = uneven(wall, rim / 2, Size(inner, h - rim / 2 - wall), 1.5f, 1.5f, inner / 2, inner / 2)
}

private val FlaskShape: Shape = GenericShape { size, _ -> addPath(Glass(size, 4).tube) }

/**
 * A test tube of reagents: glass with a rim, the layers (bottom first) with
 * each one's symbol, and, once it's full of one reagent, a cork and bubbles.
 * It glows while it's picked up, or if the hint's to pour from it.
 */
@Composable
fun FlaskView(layers: List<Int>, capacity: Int, selected: Boolean, hinted: Boolean, modifier: Modifier = Modifier) {
    val complete = layers.size == capacity && layers.toSet().size == 1
    val still = LocalReduceMotion.current

    // Layers fill from the bottom, or drain back down: from what was here to what is.
    val filling = remember { Animatable(1f) }
    var before by remember { mutableStateOf(layers) }
    var now by remember { mutableStateOf(layers) }
    if (now != layers) {
        val shared = min(now.size, layers.size)
        before = if (now.take(shared) == layers.take(shared)) now else layers
        now = layers
    }
    LaunchedEffect(now) {
        if (before == now) return@LaunchedEffect
        filling.snapTo(0f)
        filling.animateTo(1f, tween(320))
        before = now
    }
    val cork = remember { Animatable(if (complete) 1f else 0f) }
    LaunchedEffect(complete) { if (complete) cork.animateTo(1f, tween(350)) else cork.snapTo(0f) }
    val time by frameClock(complete && !still)

    val top = layers.lastOrNull()?.let { Reagent.of(it).color }
    val outline = if (selected) Lab.glow else if (hinted) Lab.yellow else Color.White.a(0.55f)
    val glow = if (selected) Lab.glow.a(0.7f) else if (hinted) Lab.yellow.a(0.6f) else if (complete && top != null) top.a(0.55f) else Color.Transparent

    Box(modifier) {
        Canvas(Modifier.fillMaxSize().glow(FlaskShape, glow, 12.dp)) {
            val (w, h) = size.width / density to size.height / density
            val glass = Glass(Size(w, h), capacity)
            // What's drawn when a change has yet to start is what was there before.
            val p = if (before == now) 1f else filling.value.let { if (it == 1f && !filling.isRunning) 0f else it }
            inDp {
                drawPath(glass.tube, Color.Black.a(0.35f))
                drawPath(glass.tube, Brush.horizontalGradient(listOf(Color.White.a(0.10f), Color.White.a(0.03f), Color.White.a(0.08f)), 0f, w))
                clipPath(glass.inside) {
                    val shown = if (before.size > now.size) before else now
                    val kept = min(before.size, now.size)
                    val moving = if (before.size > now.size) 1 - p else p
                    var bottom = h - glass.wall
                    shown.forEachIndexed { i, n ->
                        val height = glass.layer * if (i < kept) 1f else moving
                        layer(glass, Reagent.of(n), bottom, height, joined = i > 0 && shown[i - 1] == n)
                        bottom -= height
                    }
                    if (shown.isNotEmpty()) {
                        // The meniscus.
                        drawRect(Color.White.a(0.4f), Offset(glass.wall, bottom), Size(glass.inner, 1.5f))
                        // Light through a round tube: dark at the edges.
                        drawRect(Brush.horizontalGradient(0f to Color.Black.a(0.35f), 0.3f to Color.Transparent, 0.42f to Color.White.a(0.18f),
                            0.6f to Color.Transparent, 1f to Color.Black.a(0.4f), startX = glass.wall, endX = w - glass.wall),
                            Offset(glass.wall, bottom), Size(glass.inner, h - glass.wall - bottom))
                    }
                    if (complete && !still) bubbles(glass, capacity, time)
                }
                // A streak of light down the glass.
                val streak = Size(max(1.5f, w * 0.07f), h * 0.62f)
                drawRoundRect(Brush.verticalGradient(listOf(Color.White.a(0.45f), Color.White.a(0.05f)), glass.rim + h * 0.04f, glass.rim + h * 0.66f),
                    Offset(w * 0.26f - streak.width / 2, glass.rim + h * 0.04f), streak, CornerRadius(streak.width / 2))
                drawPath(glass.tube, outline, style = Stroke(if (selected || hinted) 2.2f else 1.4f))
                val lip = Size(w + 4, glass.rim)
                drawRoundRect(Color.White.a(0.22f), Offset(-2f, 0f), lip, CornerRadius(glass.rim / 2))
                drawRoundRect(outline, Offset(-2f, 0f), lip, CornerRadius(glass.rim / 2), Stroke(1.2f))
                if (cork.value > 0) cork(glass, cork.value)
            }
        }
    }
}

private fun DrawScope.layer(glass: Glass, reagent: Reagent, bottom: Float, height: Float, joined: Boolean) {
    if (height <= 0) return
    // A hair over, so there's no gap between two of the same.
    drawRect(reagent.color, Offset(glass.wall, bottom - height), Size(glass.inner, height + 0.5f))
    if (!joined) drawRect(Color.Black.a(0.25f), Offset(glass.wall, bottom - 0.75f), Size(glass.inner, 0.75f))
    val size = min(glass.inner * 0.62f, height * 0.6f)
    if (height > glass.layer * 0.5f) icon(reagent.symbol, Offset(glass.w / 2, bottom - height / 2), size, reagent.ink)
}

/** Bubbles rising through a finished flask. */
private fun DrawScope.bubbles(glass: Glass, capacity: Int, t: Double) {
    val height = glass.layer * capacity
    for (k in 0 until 7) {
        val seed = k * 0.618
        val phase = (t * (0.22 + seed % 0.15) + seed) % 1
        val at = Offset((glass.w / 2 + glass.inner * 0.3 * sin(t * 1.7 + k * 2.1)).toFloat(), (glass.h - glass.wall - height * phase).toFloat())
        drawCircle(Color.White.a(0.85f * 0.8f * (1 - phase).toFloat()), (1.2 + 1.6 * (seed * 7 % 1)).toFloat(), at, style = Stroke(0.8f))
    }
}

/** The cork, `amount` of the way in. */
private fun DrawScope.cork(glass: Glass, amount: Float) {
    val size = Size(glass.w * 0.74f, glass.rim * 2.4f)
    val top = -glass.rim * 1.1f - (1 - amount) * size.height
    val left = (glass.w - size.width) / 2
    drawPath(uneven(left, top + 1, size, 4f, 4f, 2f, 2f), Color.Black.a(0.35f * amount))
    drawPath(uneven(left, top, size, 4f, 4f, 2f, 2f), Brush.verticalGradient(listOf(rgb(0.78, 0.55, 0.32), rgb(0.55, 0.35, 0.18)), top, top + size.height), amount)
    for (i in -1..1) drawCircle(Color.Black.a(0.18f * amount), 1f, Offset(glass.w / 2 + i * (size.width * 0.18f + 2), top + size.height / 2))
}
