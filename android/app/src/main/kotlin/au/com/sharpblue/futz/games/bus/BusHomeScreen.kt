package au.com.sharpblue.futz.games.bus

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.history.PastGame
import au.com.sharpblue.futz.history.PastGamesRow
import au.com.sharpblue.futz.home.Navigator
import au.com.sharpblue.futz.home.Route

/** Bus Stop's front page: carry on, or pick a level to start from; how it's played. */
@Composable
fun BusHomeScreen(store: BusStore, navigator: Navigator) {
    var pending by remember { mutableStateOf<BusStart?>(null) }
    LaunchedEffect(Unit) { store.load() }
    fun start(start: BusStart) = go { if (store.start(start.id)) navigator.open(Route.BusGame) }

    StreetScreen(navigator::back) {
        FrontPage(14.dp) {
            Column(Modifier.padding(vertical = 8.dp), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
                Canvas(Modifier.size((Livery.all.size * 31 - 5).dp, PersonSize.HEIGHT.dp)) {
                    inDp { for (i in Livery.all.indices) personFigure(i, i, Offset(i * 31f, 0f)) }
                }
                BlindText("Match the bus to the queue")
            }
            store.inProgress?.let { game ->
                Row(Modifier.fillMaxWidth().press { navigator.open(Route.BusGame) }.streetCard(highlighted = true), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
                        Sign("Back on duty", 20)
                        Txt("${game.start.name} · level ${game.level} · ${game.carried} carried", 15, color = Street.ink.a(0.7f))
                    }
                    Ic(Sym.play, 38, Livery.of(0).color)
                }
            }
            PastGamesRow(PastGame.Bus)
            val catalog = store.catalog
            if (catalog == null) CircularProgressIndicator(Modifier.padding(16.dp))
            catalog?.starts?.forEach { entry -> StartRow(entry) { if (store.inProgress != null) pending = entry.start else start(entry.start) } }
            Column(Modifier.fillMaxWidth().streetCard(), Arrangement.spacedBy(10.dp)) {
                Sign("How to play", 18)
                val tint = Livery.of(0).color
                Rule(Sym.tap, tint, "Tap a bus at the front of its lane in the depot to send it to a stop. There are three stops.")
                Rule(Sym.people, tint, "People only board a bus the colour of their clothes, and only from the front of their queue.")
                Rule(Sym.bus, tint, "A bus leaves when its four seats are full, and frees the stop.")
                Rule(Sym.chequered, tint, "When every bus has left, the next level starts, with more buses and more colours.")
                Rule(Sym.stop, tint, "If every stop has a bus and they're all the wrong colour for the people at the front, it's over.")
            }
        }
        BusyOverlay(store.busy)
    }
    pending?.let { Confirm("Start a new game?", "Start", "The game in progress will be lost.", { pending = null }) { start(it) } }
}

/** Somewhere to start: its level on a route blind, and how you've done. */
@Composable
private fun StartRow(entry: BusCatalog.Entry, onClick: () -> Unit) =
    Row(Modifier.fillMaxWidth().press(label = "start a game at level ${entry.start.level}", onClick = onClick).streetCard(),
        Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Box(Modifier.width(62.dp), Alignment.Center) { BlindText("${entry.start.level}", 24) }
        Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
            Sign(entry.start.name, 19)
            Txt(entry.start.blurb, 12, color = Street.ink.a(0.7f))
            Txt(if (entry.played == 0) "${entry.start.buses} buses · ${entry.start.colours} colours" else "${entry.played} played${entry.best?.let { " · furthest level $it" } ?: ""}",
                12, color = Street.ink.a(0.85f), weight = FontWeight.SemiBold)
        }
        Ic(Sym.chevronRight, 20, Street.ink.a(0.4f))
    }
