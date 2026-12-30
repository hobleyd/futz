package au.com.sharpblue.futz.games.blocks

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.VerticalDivider
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.history.PastGame
import au.com.sharpblue.futz.history.PastGamesRow
import au.com.sharpblue.futz.home.Navigator
import au.com.sharpblue.futz.home.Route

/** Toy Blocks' front page: carry on, or start a game; the best score, and how it's played. */
@Composable
fun BlocksHomeScreen(store: BlocksStore, navigator: Navigator) {
    var replacing by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { store.load() }
    fun start() = go { if (store.start()) navigator.open(Route.BlocksGame) }

    ToyScreen(navigator::back) {
        FrontPage(14.dp) {
            // A little row of every kind's colour.
            Canvas(Modifier.padding(top = 8.dp).size((ToyBox.paint.size * 23).dp, 30.dp)) {
                for (kind in ToyBox.paint.indices) toyBlock(kind, Offset(kind * 23 * density, if (kind % 2 == 0) 6 * density else density), 21 * density)
            }
            Toy("Drag the pieces onto the tray", 20, weight = FontWeight.Bold)
            store.inProgress?.let { game ->
                Row(Modifier.fillMaxWidth().press { navigator.open(Route.BlocksGame) }.toyCard(highlighted = true), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
                        Toy("Back to the blocks", 18)
                        Txt("${count(game.score, "point")} · ${count(game.lines, "line")} cleared", 15, color = ToyBox.ink.a(0.7f))
                    }
                    Ic(Sym.play, 38, ToyBox.paint(6))
                }
            }
            val red = ToyBox.paint(4)
            val shape = RoundedCornerShape(16.dp)
            Row(Modifier.fillMaxWidth().press { if (store.inProgress != null) replacing = true else start() }.glow(shape, red.a(0.4f), 6.dp, 3.dp)
                .background(red, shape).padding(vertical = 14.dp), Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
                Ic(Sym.blocks, 24, Color.White)
                Toy("New Game", 20, Color.White)
            }
            store.catalog?.takeIf { it.played > 0 }?.let { catalog ->
                Row(Modifier.fillMaxWidth().toyCard(), verticalAlignment = Alignment.CenterVertically) {
                    Stat("Best", catalog.best?.toString() ?: "–")
                    VerticalDivider(Modifier.height(36.dp), color = ToyBox.ink.a(0.2f))
                    Stat("Played", "${catalog.played}")
                }
            }
            PastGamesRow(PastGame.Blocks)
            Column(Modifier.fillMaxWidth().toyCard(), Arrangement.spacedBy(10.dp)) {
                Toy("How to play", 17)
                val tint = ToyBox.paint(0)
                Rule(Sym.grid, tint, "Drag each of the three pieces onto the 8 × 8 tray. Three more come when they're all down.")
                Rule(Sym.puzzle, tint, "Pieces are the Tetris shapes, a three-block corner, lines of two, three and five, two blocks touching at a corner, a 3 × 3 square, and a big corner of five, turned any way.")
                Rule(Sym.across, tint, "Fill a row or a column and it clears.")
                Rule(Sym.times, tint, "Clear several at once for a multiplier: two lines score ×2, three ×3, and so on.")
                Rule(Sym.boxed, tint, "It's over when none of your pieces will fit.")
            }
        }
        BusyOverlay(store.busy)
    }
    if (replacing) Confirm("Start a new game?", "Start", "The game on the table will be lost.", { replacing = false }) { start() }
}

@Composable
private fun RowScope.Stat(name: String, value: String) = Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp), Alignment.CenterHorizontally) {
    Toy(value, 26)
    Txt(name, 12, color = ToyBox.ink.a(0.6f), weight = FontWeight.SemiBold)
}
