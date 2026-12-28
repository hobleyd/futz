package au.com.sharpblue.futz.games.anagram

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.animateOffsetAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import au.com.sharpblue.futz.core.*
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin

/**
 * The letters in a circle. Drag from letter to letter to spell a word; drag
 * back onto the letter before to take the last one off. Letting go hands the
 * word to `onWord`. `onTrace` follows the word as it's traced.
 *
 * `order[place]` is the letter at each place round the circle, so a shuffle
 * moves the tiles rather than relabelling them.
 */
@Composable
fun LetterWheel(letters: String, order: List<Int>, modifier: Modifier = Modifier, onTrace: (String) -> Unit, onWord: (String) -> Unit, onShuffle: () -> Unit) {
    /** The places traced so far. */
    var path by remember { mutableStateOf<List<Int>>(emptyList()) }
    var finger by remember { mutableStateOf<Offset?>(null) }
    val trace by rememberUpdatedState(onTrace)
    val spell by rememberUpdatedState(onWord)
    val shuffle by rememberUpdatedState(onShuffle)
    val view = LocalView.current

    BoxWithConstraints(modifier) {
        val layout = remember(maxWidth, maxHeight, order.size) { WheelLayout(maxWidth.value, maxHeight.value, order.size) }
        Box(Modifier.matchParentSize().pointerInput(layout, letters, order) {
            fun word() = path.joinToString("") { letters[order[it]].toString() }
            fun follow(at: Offset) {
                finger = at
                val i = layout.hit(at) ?: return
                path = when {
                    path.size >= 2 && path[path.size - 2] == i -> path.dropLast(1)
                    i !in path -> path + i
                    else -> return
                }
                view.buzz(Buzz.Selection)
                trace(word())
            }
            awaitEachGesture {
                try {
                    val down = awaitFirstDown()
                    down.consume()
                    val start = down.position / density
                    follow(start)
                    while (true) {
                        val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: return@awaitEachGesture
                        // Where it was in between, so a quick swipe doesn't jump over a letter.
                        for (past in change.historical) follow(past.position / density)
                        val at = change.position / density
                        change.consume()
                        if (change.pressed) {
                            follow(at)
                            continue
                        }
                        val traced = word()
                        if (path.isEmpty() && layout.inCenter(start) && layout.inCenter(at)) shuffle()
                        if (traced.isNotEmpty()) spell(traced)
                        break
                    }
                } finally {
                    path = emptyList()
                    finger = null
                    trace("")
                }
            }
        })
        Canvas(Modifier.matchParentSize()) {
            inDp {
                val r = layout.diameter / 2
                // A leather-topped reading table, tooled in gilt.
                drawCircle(Brush.radialGradient(listOf(Library.ink.a(0.4f), Library.ink.a(0.4f), Color.Transparent), layout.center + Offset(0f, 4f), r + 8), r + 8, layout.center + Offset(0f, 4f))
                drawCircle(Library.leather, r, layout.center)
                drawCircle(Library.gilt, r - 5, layout.center, style = Stroke(1.5f))
                drawCircle(Library.gilt.a(0.6f), r - 9, layout.center, style = Stroke(0.75f))
                drawCircle(Library.mahogany, r, layout.center, style = Stroke(4f))
                // The line from letter to letter, then on to the finger.
                val first = path.firstOrNull() ?: return@inDp
                val trail = Path().apply {
                    layout.point(first).let { moveTo(it.x, it.y) }
                    for (i in path.drop(1)) layout.point(i).let { lineTo(it.x, it.y) }
                    finger?.let { lineTo(it.x, it.y) }
                }
                drawPath(trail, Library.brightGilt.a(0.75f), style = Stroke(layout.tile * 0.16f, cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
        }
        order.forEachIndexed { place, letter ->
            key(letter) { Tile(letters.getOrElse(letter) { ' ' }, place in path, layout.point(place), layout.tile) }
        }
        // Tapped through the drag above, which would otherwise take the touch from a button.
        val size = layout.tile * 0.9f
        Box(Modifier.offset((layout.center.x - size / 2).dp, (layout.center.y - size / 2).dp).size(size.dp).alpha(if (path.isEmpty()) 1f else 0f)
            .glow(CircleShape, Color.Black.a(0.35f), 2.dp, 2.dp).background(Library.brass, CircleShape).border(1.dp, Library.mahogany.a(0.5f), CircleShape)
            .semantics {
                contentDescription = "Shuffle the letters"
                role = Role.Button
                onClick { shuffle(); true }
            }, Alignment.Center) { Ic(Sym.shuffle, size * 0.48f, Library.mahogany) }
    }
}

/** An ivory type block; gilded once it's part of the word. */
@Composable
private fun Tile(letter: Char, chosen: Boolean, center: Offset, size: Float) {
    val at by animateOffsetAsState(center, spring(0.8f, Spring.StiffnessMediumLow), label = "tile")
    val scale by animateFloatAsState(if (chosen) 1.08f else 1f, spring(0.7f, 1500f), label = "chosen")
    val shape = RoundedCornerShape((size * 0.2f).dp)
    Box(Modifier.zIndex(if (chosen) 1f else 0f).size(size.dp).graphicsLayer {
        translationX = (at.x - size / 2) * density
        translationY = (at.y - size / 2) * density
        scaleX = scale
        scaleY = scale
    }.glow(shape, Color.Black.a(0.35f), if (chosen) 4.dp else 2.dp, if (chosen) 3.dp else 2.dp)
        .background(if (chosen) Library.brass else paperBrush, shape)
        .border(1.dp, if (chosen) Library.mahogany.a(0.5f) else Library.faded.a(0.35f), shape), Alignment.Center) {
        Fixed { Serif("$letter", size * 0.56f, if (chosen) Library.ink else Library.ink.a(0.9f), bold = true) }
    }
}

/** Where each letter sits: evenly round a circle, first at the top. */
class WheelLayout(width: Float, height: Float, count: Int) {
    val center = Offset(width / 2, height / 2)
    private val count = maxOf(count, 1)
    val tile: Float
    private val radius: Float

    init {
        val side = min(width, height)
        // Tiles as big as fit round the circle, up to a comfortable size.
        val gap = sin(PI.toFloat() / this.count)
        tile = min(side * 0.24f, side * gap / (1 + 2 * gap) * 0.9f)
        radius = side / 2 - tile / 2 - 4
    }

    val diameter: Float get() = (radius + tile / 2 + 4) * 2

    fun point(i: Int): Offset {
        val angle = 2 * PI.toFloat() * i / count
        return Offset(center.x + radius * sin(angle), center.y - radius * cos(angle))
    }

    fun inCenter(at: Offset) = (center - at).getDistance() < tile / 2

    /**
     * The letter under `at`. The target is a little smaller than the tile, so
     * a trace that cuts past a letter's edge doesn't pick it up.
     */
    fun hit(at: Offset): Int? = (0 until count).firstOrNull { (point(it) - at).getDistance() < tile * 0.42f }
}
