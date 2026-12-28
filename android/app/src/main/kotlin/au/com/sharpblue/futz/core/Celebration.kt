package au.com.sharpblue.futz.core

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.spring
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.home.Workshop
import kotlinx.coroutines.delay
import kotlinx.serialization.Serializable
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

/** A best of your own, beaten (core/src/records.rs). */
@Serializable
data class Record(
    val title: String,
    val detail: String,
    /** How big a win, over 0 and up to 1: by how much, and how long the last one stood. */
    val size: Double,
)

/**
 * Fireworks for a beaten best. The engine says so with the last move, which
 * may still be playing out on the screen, so it waits for the game's end to be
 * shown ([TheEnd]). Only your own games' engine tells it, not matches'.
 */
object Celebration {
    var showing by mutableStateOf<Record?>(null)
        private set
    private var waiting: Record? = null
    /** Games' ends on the screen. */
    private var ends = 0

    fun beat(record: Record) {
        waiting = record
        if (ends > 0) show()
    }

    fun endShown() {
        ends += 1
        show()
    }

    fun endGone() {
        ends -= 1
    }

    /** Off to another screen, perhaps before the end was shown. */
    fun leftGame() = show()

    fun done(record: Record) {
        if (showing === record) showing = null
    }

    private fun show() {
        showing = waiting ?: return
        waiting = null
    }
}

/** Goes with whatever a game shows when it's over. */
@Composable
fun TheEnd() = DisposableEffect(Unit) {
    Celebration.endShown()
    onDispose { Celebration.endGone() }
}

/** One firework: up, then out in a ball of sparks. Times in seconds, lengths in dp, places as shares of the screen. */
class Shell(
    val launch: Double, val x: Double, val y: Double, val drift: Double, val radius: Double, val colour: Int, val second: Int, val sparks: Int,
    val style: Style, val turn: Double,
) {
    enum class Style { Ball, Ring, Willow }

    val burst get() = launch + RISE
    val life get() = if (style == Style.Willow) 2.4 else 1.6

    companion object {
        const val RISE = 0.8
    }
}

/** The fireworks for a win of `size`: more of them, bigger and for longer, the bigger it is. */
class Display(size: Double, seed: Long) {
    val shells: List<Shell>
    val duration: Double

    init {
        val s = size.coerceIn(0.0, 1.0)
        val dice = Lcg(seed).apply { step() }
        val count = 3 + (s * 27).toInt()
        val over = 1.2 + 6.3 * s
        fun shell(launch: Double, big: Double) = Shell(
            launch = launch,
            x = 0.14 + 0.72 * dice.next(),
            y = 0.14 + 0.34 * dice.next(),
            drift = (dice.next() - 0.5) * 0.12,
            radius = (70 + 80 * s) * (0.75 + 0.5 * dice.next()) * big,
            colour = (dice.next() * COLOURS.size).toInt(),
            second = (dice.next() * COLOURS.size).toInt(),
            sparks = 26 + (30 * s).toInt(),
            // The fancy ones are for the bigger wins.
            style = dice.next().let { if (it < 0.3 * s) Shell.Style.Willow else if (it < 0.6 * s) Shell.Style.Ring else Shell.Style.Ball },
            turn = dice.next() * 2 * PI,
        )
        val steady = List(count) { i -> shell(over * (i + 0.6 * dice.next()) / count, 1.0) }
        // The biggest go out with a bang.
        val finale = if (s < FINALE) emptyList() else List((4 + 6 * s).toInt()) { shell(over + 0.5 + 0.5 * dice.next(), 1.25) }
        shells = steady + finale
        duration = max(3.5, shells.maxOf { it.burst + it.life })
    }

    companion object {
        const val FINALE = 0.6
        val COLOURS = listOf(rgb(1.0, 0.36, 0.30), rgb(1.0, 0.78, 0.30), rgb(0.42, 0.92, 0.52), rgb(0.38, 0.74, 1.0), rgb(0.80, 0.52, 1.0), rgb(1.0, 0.56, 0.80), rgb(1.0, 0.97, 0.88))
    }
}

private fun DrawScope.draw(shell: Shell, t: Double) {
    val width = size.width.toDouble()
    val height = size.height.toDouble()
    val colour = Display.COLOURS[shell.colour]
    val pop = Offset((shell.x * width).toFloat(), (shell.y * height).toFloat())
    if (t < shell.launch) return
    if (t < shell.burst) {
        // Up, slowing as it goes, with a tail.
        fun at(time: Double): Offset {
            val p = 1 - (1 - (time / Shell.RISE).coerceIn(0.0, 1.0)).pow(2)
            return Offset(((shell.x + shell.drift * (1 - p)) * width).toFloat(), (height + (shell.y * height - height) * p).toFloat())
        }
        val up = t - shell.launch
        drawLine(colour.a(0.35f), at(up - 0.12), at(up), 2.5.dp.toPx(), StrokeCap.Round)
        drawCircle(Color.White, 2.dp.toPx(), at(up))
        return
    }
    val age = (t - shell.burst) / shell.life
    if (age >= 1) return
    val seconds = t - shell.burst
    val reach = shell.radius.dp.toPx()
    val willow = shell.style == Shell.Style.Willow
    val fall = (if (willow) 60 else 34).dp.toPx()
    if (seconds < 0.18) drawCircle(Color.White.a((0.5 * (1 - seconds / 0.18)).toFloat()), reach * 0.45f, pop)
    val fade = (1 - age).pow(0.9).toFloat()
    val tail = if (willow) 0.22 else 0.09
    for (i in 0 until shell.sparks) {
        // Evenly round, but each its own way out: a ball seen from the side.
        val angle = shell.turn + i * GOLDEN
        val far = if (shell.style == Shell.Style.Ring) 1.0 else ((i + 0.5) / shell.sparks).pow(0.5)
        val way = if (shell.style == Shell.Style.Ring) shell.turn + 2 * PI * i / shell.sparks else angle
        fun at(time: Double): Offset {
            val out = 1 - (1 - (time / shell.life).coerceIn(0.0, 1.0)).pow(3)
            return Offset((pop.x + cos(way) * reach * far * out).toFloat(), (pop.y + sin(way) * reach * far * out + fall * time * time).toFloat())
        }
        val ink = if (willow) Display.COLOURS[1] else if (i % 3 == 0) Display.COLOURS[shell.second] else colour
        // Glittering as they go out.
        val glint = if (age > 0.55 && (i + (seconds * 14).toInt()) % 3 == 0) 0.35f else 1f
        drawLine(ink.a(fade * glint), at(max(0.0, seconds - tail)), at(seconds), (2.6f - 1.2f * age.toFloat()).dp.toPx(), StrokeCap.Round)
    }
}

/** The angle a sunflower puts between its seeds. */
private const val GOLDEN = 2.399963229728653

/** Over everything, while there's something to celebrate; what's under it can still be tapped. */
@Composable
fun CelebrationOverlay() {
    val record = Celebration.showing ?: return
    key(record) { Show(record) }
}

@Composable
private fun Show(record: Record) {
    val still = LocalReduceMotion.current
    val display = remember { Display(record.size, System.nanoTime()) }
    val start = remember { now() }
    val clock = frameClock(!still)
    var up by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        up = true
        delay((max(if (still) 5.0 else 0.0, display.duration) * 1000).toLong())
        up = false
        delay(400)
        Celebration.done(record)
    }
    Box(Modifier.fillMaxSize()) {
        if (!still) Canvas(Modifier.fillMaxSize()) {
            val t = clock.value - start
            // Night falls, so they show up over a pale game too.
            val dusk = min(1.0, min(t / 0.4, (display.duration - t) / 0.8)).coerceAtLeast(0.0)
            drawRect(Color.Black.a((dusk * (0.62 + 0.16 * record.size)).toFloat()))
            for (shell in display.shells) draw(shell, t)
        }
        AnimatedVisibility(up, Modifier.align(Alignment.TopCenter).windowInsetsPadding(WindowInsets.safeDrawing).padding(top = 60.dp, start = 24.dp, end = 24.dp),
            enter = scaleIn(spring(0.6f, 300f), 0.7f) + fadeIn(), exit = fadeOut()) {
            val shape = RoundedCornerShape(16.dp)
            Column(Modifier.widthIn(max = 420.dp).background(Workshop.soot.a(0.92f), shape).border(1.dp, Workshop.brass.a(0.6f), shape)
                .padding(horizontal = 20.dp, vertical = 12.dp).semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
                Arrangement.spacedBy(3.dp), Alignment.CenterHorizontally) {
                Txt(record.title, 24, color = Workshop.flame, family = Fonts.didone, weight = FontWeight.Bold, align = TextAlign.Center)
                Txt(record.detail, 14, color = Workshop.ash, align = TextAlign.Center)
            }
        }
    }
}
