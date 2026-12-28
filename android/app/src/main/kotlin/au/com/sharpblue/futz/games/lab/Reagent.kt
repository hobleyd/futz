package au.com.sharpblue.futz.games.lab

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*

/**
 * The lab's reagents: a colour, a name and a symbol each, so they can be told
 * apart without telling colours apart. The engine numbers them 0–13.
 */
class Reagent(val name: String, val color: Color, val symbol: ImageVector) {
    /** Dark ink on a bright reagent, light on a dark one. */
    val ink: Color = if (0.299 * color.red + 0.587 * color.green + 0.114 * color.blue > 0.55) Color.Black.a(0.42f) else Color.White.a(0.62f)

    companion object {
        private val all = listOf(
            Reagent("Toxic Green", rgb(0.36, 0.92, 0.18), Sym.atom),
            Reagent("Plasma Pink", rgb(1.00, 0.24, 0.62), Sym.heart),
            Reagent("Cobalt", rgb(0.20, 0.40, 1.00), Sym.drop),
            Reagent("Molten Orange", rgb(1.00, 0.50, 0.05), Sym.flame),
            Reagent("Ultraviolet", rgb(0.58, 0.24, 0.95), Sym.sparkles),
            Reagent("Acid Yellow", rgb(0.98, 0.90, 0.12), Sym.bolt),
            Reagent("Arterial Red", rgb(0.82, 0.06, 0.14), Sym.cross),
            Reagent("Coolant", rgb(0.10, 0.88, 0.96), Sym.snowflake),
            Reagent("Swamp Mud", rgb(0.52, 0.33, 0.12), Sym.leaf),
            Reagent("Ectoplasm", rgb(0.72, 1.00, 0.84), Sym.moon),
            Reagent("Bone White", rgb(0.93, 0.91, 0.86), Sym.circle),
            Reagent("Graphite", rgb(0.36, 0.38, 0.46), Sym.square),
            Reagent("Salmon Serum", rgb(1.00, 0.63, 0.52), Sym.star),
            Reagent("Deep Teal", rgb(0.00, 0.52, 0.46), Sym.triangle),
        )

        fun of(n: Int): Reagent = all[n.mod(all.size)]
    }
}

object Lab {
    /** The lab's glow: the green of something that shouldn't be glowing. */
    val glow = rgb(0.45, 1.0, 0.45)
    val quiet = Color.White.a(0.6f)
    val yellow = rgb(1.0, 0.84, 0.04)
    val orange = rgb(1.0, 0.62, 0.04)
}

/** Lab notes, chalked on the board. */
@Composable
fun LabNote(text: String, size: Number, modifier: Modifier = Modifier) = Txt(text, size, modifier, Lab.glow, Fonts.chalk, FontWeight.Bold, maxLines = 1)

/** The lab at night: a dark bench under a green lamp, on graph paper. */
@Composable
private fun LabBackground() = Canvas(Modifier.fillMaxSize()) {
    drawRect(vertical(rgb(0.03, 0.07, 0.06), rgb(0.02, 0.03, 0.05)))
    drawRect(Brush.radialGradient(listOf(rgb(0.2, 0.9, 0.4).a(0.16f), Color.Transparent), Offset(size.width / 2, size.height * 0.35f), 420 * density))
    val step = 22 * density
    val line = rgb(0.4, 1.0, 0.6).a(0.045f)
    for (i in 0..(size.width / step).toInt()) drawLine(line, Offset(i * step, 0f), Offset(i * step, size.height), 0.5f * density)
    for (i in 0..(size.height / step).toInt()) drawLine(line, Offset(0f, i * step), Offset(size.width, i * step), 0.5f * density)
}

@Composable
fun LabScreen(title: @Composable () -> Unit, onBack: () -> Unit, menu: List<MenuItem> = emptyList(), content: @Composable BoxScope.() -> Unit) =
    GameScreen(true, Color.White, Lab.glow, { LabBackground() }, onBack, title, menu, content = content)

fun Modifier.labPanel(edge: Color = Lab.glow.a(0.18f)): Modifier = panel(Color.Black.a(0.45f), edge, 16.dp)
