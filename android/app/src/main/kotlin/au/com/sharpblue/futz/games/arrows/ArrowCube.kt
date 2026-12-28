package au.com.sharpblue.futz.games.arrows

import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.input.pointer.util.addPointerInputChange
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import kotlinx.coroutines.delay
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import androidx.compose.ui.graphics.Path as Outline

/** The cube and its arrows. Drag to turn it (a flick keeps it going); tap an arrow to send it off. */
@Composable
fun ArrowCube(game: ArrowsGame, slides: List<ArrowsStore.Slide>, motion: CubeMotion, onMotion: (CubeMotion) -> Unit, modifier: Modifier = Modifier, onTap: (Int) -> Unit) {
    val still = LocalReduceMotion.current
    val time = frameClock(slides.isNotEmpty() || motion.duration > 0)
    val moving by rememberUpdatedState(motion)
    val turned by rememberUpdatedState(onMotion)
    val tapped by rememberUpdatedState(onTap)
    val playing by rememberUpdatedState(game)
    LaunchedEffect(motion) {
        if (motion.duration <= 0) return@LaunchedEffect
        delay((motion.duration * 1000).toLong())
        turned(CubeMotion.still(motion.end))
    }
    BoxWithConstraints(modifier.semantics { contentDescription = "Cube" }) {
        val size = Size(maxWidth.value, maxHeight.value)
        val n = game.level.size
        val pens = remember { Pens() }
        Canvas(Modifier.fillMaxSize().pointerInput(size, still) {
            // A finger across half the cube turns it about a quarter. In dp, so per pixel it's less.
            val radians = 3.4f / min(size.width, size.height).coerceAtLeast(1f) / density
            awaitEachGesture {
                val down = awaitFirstDown()
                down.consume()
                val velocity = VelocityTracker()
                velocity.addPointerInputChange(down)
                /** How the cube was turned when the finger went down, once it's moved enough to be a drag. */
                var held: Turn? = null
                while (true) {
                    val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                    change.consume()
                    velocity.addPointerInputChange(change)
                    val moved = change.position - down.position
                    if (held == null && moved.getDistance() > 9 * density) held = moving.turn(now())
                    held?.let { turned(CubeMotion.still(CubeMotion.dragged(it, moved * radians))) }
                    if (change.pressed) continue
                    if (held == null) {
                        CubeView(moving.turn(now()), size, n).arrow(down.position / density, playing.arrows)?.let(tapped)
                    } else if (!still) {
                        val v = velocity.calculateVelocity()
                        turned(CubeMotion.coasting(moving.turn(now()), Offset(v.x, v.y) * radians, now()))
                    }
                    break
                }
            }
        }) {
            val now = if (motion.duration > 0 || slides.isNotEmpty()) maxOf(time.value, slides.maxOfOrNull { it.start } ?: 0.0) else 0.0
            val view = CubeView(motion.turn(now), size, n)
            inDp { cube(game, slides, view, now, still, pens) }
        }
        // For TalkBack: the arrows on the side turned most towards you.
        if (motion.duration == 0.0) {
            val view = CubeView(motion.end, size, n)
            val face = CubeFace.all.indices.maxBy { view.facing(it) }
            for (arrow in game.arrows) if (arrow.isOn(face)) key(arrow.id) {
                val (on, row, col) = arrow.cells.first { it[0] == face }
                val at = view.project(Offset(col + 0.5f, row + 0.5f), on)
                val head = arrow.cells[0]
                Box(Modifier.offset((at.x - 12).dp, (at.y - 12).dp).size(24.dp).semantics {
                    contentDescription = "Arrow pointing ${arrow.direction}, head at row ${head[1] + 1}, column ${head[2] + 1}, side ${CubeFace.name(head[0])}"
                    role = Role.Button
                    onClick("send it off") { tapped(arrow.id); true }
                })
            }
        }
    }
}

/** Android's own paints, as Compose hasn't a way to draw in perspective. */
private class Pens {
    val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
        strokeWidth = ArrowShape.THICKNESS * UNIT
    }
    /** Each side's letter, big, about its middle. */
    val letters = CubeFace.all.indices.map { face ->
        val paint = Paint().apply {
            typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
            textSize = 100f
        }
        val bounds = android.graphics.Rect()
        paint.getTextBounds(CubeFace.name(face), 0, 1, bounds)
        Path().also { paint.getTextPath(CubeFace.name(face), 0, 1, -bounds.exactCenterX(), -bounds.exactCenterY(), it) }
    }

    companion object {
        /** A square's size as faces are drawn, before they're put in perspective: big enough for smooth curves. */
        const val UNIT = 100f
    }
}

private fun DrawScope.cube(game: ArrowsGame, slides: List<ArrowsStore.Slide>, view: CubeView, now: Double, still: Boolean, pens: Pens) {
    val n = game.level.size
    val whole = n * Pens.UNIT
    val faces = CubeFace.all.indices.filter { view.facing(it) > 0 }.map { face ->
        val corners = listOf(Offset(0f, 0f), Offset(n.toFloat(), 0f), Offset(n.toFloat(), n.toFloat()), Offset(0f, n.toFloat())).map { view.project(it, face) }
        val perspective = Matrix().apply {
            setPolyToPoly(floatArrayOf(0f, 0f, whole, 0f, whole, whole, 0f, whole), 0, corners.flatMap { listOf(it.x, it.y) }.toFloatArray(), 0, 4)
        }
        Triple(face, outline(corners, closed = true), perspective)
    }
    /** Draws on a face, flat, in its own units. */
    fun on(outline: Outline, perspective: Matrix, draw: android.graphics.Canvas.() -> Unit) = clipPath(outline) {
        val canvas = drawContext.canvas.nativeCanvas
        canvas.save()
        canvas.concat(perspective)
        canvas.draw()
        canvas.restore()
    }
    for ((face, outline, perspective) in faces) {
        drawPath(outline, DrawingOffice.face.mix(DrawingOffice.shade, 0.6f * (1 - view.facing(face).toFloat())))
        on(outline, perspective) {
            // The side's letter, big and faint, then the squares' middles.
            save()
            translate(whole / 2, whole / 2)
            scale(whole / 142, whole / 142)
            pens.fill.color = DrawingOffice.line.a(0.13f).toArgb()
            drawPath(pens.letters[face], pens.fill)
            restore()
            pens.fill.color = DrawingOffice.line.a(0.35f).toArgb()
            for (r in 0 until n) for (c in 0 until n) drawCircle((c + 0.5f) * Pens.UNIT, (r + 0.5f) * Pens.UNIT, 0.045f * Pens.UNIT, pens.fill)
        }
    }
    // All the edges, then the arrows, which go over them.
    for ((_, outline) in faces) drawPath(outline, DrawingOffice.line.a(0.7f), style = Stroke(1.5f, join = StrokeJoin.Round))
    for ((face, outline, perspective) in faces) on(outline, perspective) { arrows(game, slides, face, now, still, pens) }
    for ((face) in faces) sparks(slides, view, face, now)
}

private fun outline(points: List<Offset>, closed: Boolean) = Outline().apply {
    points.forEachIndexed { i, p -> if (i == 0) moveTo(p.x, p.y) else lineTo(p.x, p.y) }
    if (closed) close()
}

/** The arrows, as much of them as is on this face. */
private fun android.graphics.Canvas.arrows(game: ArrowsGame, slides: List<ArrowsStore.Slide>, face: Int, now: Double, still: Boolean, pens: Pens) {
    fun draw(arrow: CubeArrow, along: Float, red: Float, alpha: Float = 1f) {
        val color = DrawingOffice.ink(arrow.ink).mix(DrawingOffice.redPencil, red).a(alpha).toArgb()
        val parts = ArrowShape.parts(arrow, along, face)
        pens.stroke.color = color
        for (line in parts.body) drawPath(outline(line.map { it * Pens.UNIT }, closed = false).asAndroidPath(), pens.stroke)
        pens.fill.color = color
        parts.tip?.let { tip -> drawPath(outline(tip.map { it * Pens.UNIT }, closed = true).asAndroidPath(), pens.fill) }
    }
    for (arrow in game.arrows) {
        if (!arrow.isOn(face) || slides.any { it.arrow.id == arrow.id }) continue
        // One that's just been hit blushes too.
        draw(arrow, 0f, 0.6f * (slides.filter { it.hit == arrow.id }.maxOfOrNull { redness(it, now) } ?: 0f))
    }
    for (slide in slides) {
        if (!slide.arrow.isOn(face)) continue
        val u = progress(slide, now)
        val along = when {
            still -> 0f
            slide.hit != null -> ArrowShape.bump(u) * (slide.clear + ArrowShape.REACH)
            // Speeding up, till its tail's over the edge.
            else -> u * (0.4f + 0.6f * u) * (slide.clear + slide.arrow.cells.size + 0.5f)
        }
        draw(slide.arrow, along, redness(slide, now), if (still && slide.hit == null) 1 - u else 1f)
    }
}

/** A flash along the edge where an arrow's head hits it, and a ring where one's hit another. */
private fun DrawScope.sparks(slides: List<ArrowsStore.Slide>, view: CubeView, face: Int, now: Double) {
    for (slide in slides) {
        if (slide.arrow.face != face) continue
        val u = progress(slide, now)
        val (dr, dc) = slide.arrow.heading
        val (_, row, col) = slide.arrow.cells[0]
        val out = slide.clear + 0.5f
        val at = Offset(col + 0.5f + dc * out, row + 0.5f + dr * out)
        if (slide.hit == null) {
            val half = 0.35f + 0.5f * u
            drawLine(DrawingOffice.highlighter.a(sin(PI.toFloat() * u)), view.project(Offset(at.x - dr * half, at.y - dc * half), face),
                view.project(Offset(at.x + dr * half, at.y + dc * half), face), 6f, StrokeCap.Round)
        } else {
            val since = (u - ArrowShape.CONTACT) / (1 - ArrowShape.CONTACT)
            if (since <= 0) continue
            val r = 0.15f + 0.5f * since
            val ring = List(32) { val angle = it / 32f * 2 * PI.toFloat(); view.project(at + Offset(cos(angle), sin(angle)) * r, face) }
            drawPath(outline(ring, closed = true), DrawingOffice.redPencil.a(1 - since), style = Stroke(3f))
        }
    }
}

private fun progress(slide: ArrowsStore.Slide, now: Double): Float = ((now - slide.start) / slide.duration).coerceIn(0.0, 1.0).toFloat()

/** How red a miss is: at once when it hits, then fading. */
private fun redness(slide: ArrowsStore.Slide, now: Double): Float {
    if (slide.hit == null) return 0f
    val u = progress(slide, now)
    return if (u < ArrowShape.CONTACT) 0f else 1 - ((u - ArrowShape.CONTACT) / (1 - ArrowShape.CONTACT)).pow(3)
}
