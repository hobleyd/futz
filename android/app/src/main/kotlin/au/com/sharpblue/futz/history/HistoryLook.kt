package au.com.sharpblue.futz.history

import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.games.anagram.*
import au.com.sharpblue.futz.games.arrows.*
import au.com.sharpblue.futz.games.blocks.*
import au.com.sharpblue.futz.games.bus.*
import au.com.sharpblue.futz.games.hexes.*
import au.com.sharpblue.futz.games.lab.*
import au.com.sharpblue.futz.games.sudoku.*

/** A game's own colours, lettering and screen, for its past results. */
class HistoryLook(
    val ink: Color,
    /** The games before, and small print. */
    val faint: Color,
    /** The latest. */
    val accent: Color,
    /** What's behind the graph, near enough. */
    val ground: Color,
    val card: Modifier.() -> Modifier,
    val words: @Composable (text: String, size: Int, color: Color, modifier: Modifier) -> Unit,
    val screen: @Composable (onBack: () -> Unit, content: @Composable BoxScope.() -> Unit) -> Unit,
    /** A card to read a graph on, if what's behind the game's own would show through. */
    val page: Modifier.() -> Modifier = card,
)

private const val TITLE = "Past games"

val PastGame.look: HistoryLook get() = when (this) {
    PastGame.Sudoku -> sudoku
    PastGame.Anagram -> anagram
    PastGame.Lab -> lab
    PastGame.Blocks -> blocks
    PastGame.Hexes -> hexes
    PastGame.Bus -> bus
    PastGame.Arrows -> arrows
}

private val sudoku = HistoryLook(Chalk.white, Chalk.white.a(0.65f), Chalk.yellow, Chalk.slate,
    { panel(Chalk.white.a(0.06f), Color.Transparent, 12.dp, padding = 16.dp) },
    { text, size, color, modifier -> Chalked(text, size, color, FontWeight.Bold, modifier, maxLines = 1) },
    { back, content -> BlackboardScreen({ Chalked(TITLE, 20, weight = FontWeight.Bold) }, back, content = content) },
    { panel(Chalk.slate.a(0.94f), Chalk.white.a(0.15f), 12.dp, padding = 16.dp) })

private val anagram = HistoryLook(Library.ink, Library.faded, Library.stamp, Library.paper,
    { libraryCard().padding(14.dp) },
    { text, size, color, modifier -> Serif(text, size, color, bold = true, modifier = modifier, maxLines = 1) },
    { back, content -> LibraryScreen({ Serif(TITLE, 19, bold = true) }, back, content = content) })

private val lab = HistoryLook(Color.White, Lab.quiet, Lab.glow, Color(0xFF040A08),
    { labPanel() },
    { text, size, color, modifier -> Txt(text, size, modifier, color, weight = FontWeight.SemiBold, maxLines = 1) },
    { back, content -> LabScreen({ LabNote(TITLE, 20) }, back, content = content) })

private val blocks = HistoryLook(ToyBox.ink, ToyBox.ink.a(0.65f), ToyBox.paint(4), ToyBox.cream,
    { toyCard() },
    { text, size, color, modifier -> Toy(text, size, color, modifier = modifier) },
    { back, content -> ToyScreen(back, title = TITLE, content = content) })

private val hexes = HistoryLook(NightSky.starlight, NightSky.mist, NightSky.moon, NightSky.glass,
    { nightCard() },
    { text, size, color, modifier -> Spell(text, size, color, modifier = modifier) },
    { back, content -> NightScreen(TITLE, back, content = content) },
    { panel(NightSky.glass.a(0.96f), NightSky.starlight.a(0.18f), 16.dp) })

private val bus = HistoryLook(Street.ink, Street.ink.a(0.65f), Livery.of(0).color, Street.card,
    { streetCard() },
    { text, size, color, modifier -> Sign(text, size, color, modifier) },
    { back, content -> StreetScreen(back, title = TITLE, content = content) })

private val arrows = HistoryLook(DrawingOffice.line, DrawingOffice.faint, DrawingOffice.highlighter, DrawingOffice.shade,
    { blueprintCard() },
    { text, size, color, modifier -> Lettering(text, size, color, modifier = modifier) },
    { back, content -> BlueprintScreen(TITLE, back, content = content) })
