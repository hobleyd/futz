package au.com.sharpblue.futz.games.anagram

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*

/**
 * Anagrams' look: a reading room. Parchment, sepia ink, gilt, leather and
 * mahogany, set in Baskerville's type, with a typewriter for request slips.
 */
object Library {
    val ink = rgb(0.17, 0.11, 0.07)
    val faded = rgb(0.42, 0.33, 0.24)
    val parchment = rgb(0.96, 0.92, 0.82)
    val paper = rgb(0.99, 0.97, 0.91)
    val gilt = rgb(0.72, 0.53, 0.17)
    val brightGilt = rgb(0.90, 0.74, 0.36)
    val leather = rgb(0.16, 0.29, 0.22)
    val mahogany = rgb(0.40, 0.18, 0.11)
    val stamp = rgb(0.66, 0.18, 0.16)
    /** In a match, the other player's words: another reader's ink. */
    val rival = rgb(0.17, 0.29, 0.55)

    /** Wood, for drawers and shelves. */
    val wood = vertical(rgb(0.55, 0.30, 0.16), rgb(0.36, 0.18, 0.09))
    val brass = vertical(rgb(0.96, 0.84, 0.52), rgb(0.70, 0.52, 0.20))
}

/** Words set in Baskerville's type. */
@Composable
fun Serif(
    text: String, size: Number, color: Color = Library.ink, bold: Boolean = false, italic: Boolean = false, modifier: Modifier = Modifier,
    tracking: Number = 0, align: TextAlign? = null, maxLines: Int = Int.MAX_VALUE, shrink: Float? = null,
) = Txt(text, size, modifier, color, Fonts.baskerville, if (bold) FontWeight.SemiBold else FontWeight.Normal, italic, align, maxLines, tracking, shrink = shrink)

/** An old page: parchment, darker at the edges, with a fine grain. */
@Composable
fun LibraryBackground() = Canvas(Modifier.fillMaxSize()) {
    drawRect(Library.parchment)
    val inner = 180f / 620
    drawRect(Brush.radialGradient(0f to Color.Transparent, inner to Color.Transparent, 1f to rgb(0.55, 0.38, 0.18).a(0.22f), radius = 620 * density))
    val rng = Lcg(0x5EED)
    repeat(900) {
        val seed = rng.step()
        val at = Offset((seed ushr 40 and 0xFFFF) / 65535f * size.width, (seed ushr 20 and 0xFFFF) / 65535f * size.height)
        drawCircle(Library.faded.a(0.12f), ((seed and 3) * 0.35f + 0.3f) / 2 * density, at)
    }
}

/** A reading room screen: its light, its parchment, and a title bar to suit. */
@Composable
fun LibraryScreen(title: @Composable () -> Unit, onBack: () -> Unit, menu: List<MenuItem> = emptyList(), content: @Composable BoxScope.() -> Unit) =
    GameScreen(false, Library.ink, Library.mahogany, { LibraryBackground() }, onBack, title, menu, content = content)

/** A card of good paper, lightly shadowed. */
fun Modifier.libraryCard(corner: Dp = 6.dp): Modifier {
    val shape = RoundedCornerShape(corner)
    return glow(shape, Library.ink.a(0.15f), 3.dp, 2.dp).background(Library.paper, shape).border(0.75.dp, Library.faded.a(0.25f), shape)
}

/** A leather-and-gilt button. */
@Composable
fun LibraryButton(text: String, modifier: Modifier = Modifier, prominent: Boolean = true, enabled: Boolean = true, busy: Boolean = false, onClick: () -> Unit) {
    val shape = RoundedCornerShape(8.dp)
    Row(modifier.press(enabled, onClick = onClick).alpha(if (enabled) 1f else 0.5f)
        .background(if (prominent) Library.leather else Library.paper, shape)
        .border(1.dp, if (prominent) Library.gilt else Library.mahogany.a(0.4f), shape)
        .padding(3.dp).border(0.5.dp, Library.gilt.a(if (prominent) 0.45f else 0f), RoundedCornerShape(6.dp))
        .padding(horizontal = 13.dp, vertical = 7.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        val color = if (prominent) Library.brightGilt else Library.mahogany
        if (busy) CircularProgressIndicator(Modifier.size(16.dp), color, 2.dp)
        Serif(text, 17, color, bold = true, maxLines = 1)
    }
}

val paperBrush = SolidColor(Library.paper)
