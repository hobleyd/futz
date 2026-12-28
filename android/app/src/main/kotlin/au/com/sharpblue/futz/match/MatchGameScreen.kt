package au.com.sharpblue.futz.match

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.games.anagram.AnagramGameScreen
import au.com.sharpblue.futz.games.anagram.Library
import au.com.sharpblue.futz.games.blocks.BlocksGameScreen
import au.com.sharpblue.futz.games.hexes.HexesGameScreen
import au.com.sharpblue.futz.games.lab.LabGameScreen
import au.com.sharpblue.futz.games.sudoku.SudokuGameScreen
import au.com.sharpblue.futz.home.Navigator
import au.com.sharpblue.futz.home.Route
import au.com.sharpblue.futz.home.Workshop
import au.com.sharpblue.futz.home.WorkshopBackground
import kotlinx.coroutines.delay

/** What the bar takes from the game's screen, before it's decided. */
const val MATCH_BAR_HEIGHT = 92f

/** A match in play: the game's own screen, with a bar for the other player, the clock and, once it's decided, who won. */
@Composable
fun MatchGameScreen(match: MatchCoordinator, navigator: Navigator) {
    // The host went back to pick another: so does this phone.
    OnChange(match.setup == null) { _, none -> if (none && navigator.path.lastOrNull() == Route.MatchGame) navigator.back() }
    val setup = match.setup
    if (setup == null) {
        Box(Modifier.fillMaxSize()) { WorkshopBackground() }
        return
    }
    LaunchedEffect(match) {
        snapshotFlow { match.standing }.collect { standing -> standing?.let(match::report) }
    }
    val bar: @Composable () -> Unit = {
        MatchBar(match, setup, onLobby = {
            match.backToLobby()
            if (navigator.path.lastOrNull() == Route.MatchGame) navigator.back()
        }, onLeave = { navigator.path = emptyList() })
    }
    val nowhere = {}
    CompositionLocalProvider(LocalMatchBar provides bar) {
        key(setup.id) {
            when (setup.game) {
                is MatchGame.Anagram -> AnagramGameScreen(match.anagram, nowhere)
                is MatchGame.Sudoku -> SudokuGameScreen(match.sudoku, nowhere) {}
                is MatchGame.Lab -> LabGameScreen(match.lab, nowhere)
                MatchGame.Blocks -> BlocksGameScreen(match.blocks, nowhere)
                is MatchGame.Hexes -> HexesGameScreen(match.hexes, nowhere)
            }
        }
    }
}

/**
 * Above the game: who you're playing and how they're doing, the clock, and a
 * way to give up. Once it's decided, who won and what next.
 */
@Composable
private fun MatchBar(match: MatchCoordinator, setup: MatchSetup, onLobby: () -> Unit, onLeave: () -> Unit) {
    val verdict = match.verdict
    Feel(verdict?.result, Buzz.Success) { _, result -> result == MatchVerdict.Result.Won }
    Feel(verdict?.result, Buzz.Error) { _, result -> result == MatchVerdict.Result.Lost || result == MatchVerdict.Result.Draw }
    CompositionLocalProvider(LocalContentColor provides Workshop.ash) {
        Column(Modifier.fillMaxWidth().background(Workshop.soot.a(0.92f)).animateContentSize()) {
            // It's squeezed in, whatever the phone's text size.
            Fixed { if (verdict == null) Playing(match, setup) else Decided(match, verdict, onLobby, onLeave) }
            Box(Modifier.fillMaxWidth().height(0.5.dp).background(Color.White.a(0.2f)))
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Playing(match: MatchCoordinator, setup: MatchSetup) {
    /** Showing the other player's board big. */
    var peeking by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().height(MATCH_BAR_HEIGHT.dp).padding(horizontal = 12.dp, vertical = 8.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        match.theirBoard?.let { board ->
            val shape = RoundedCornerShape(8.dp)
            MiniBoard(board, Modifier.press(label = "show it bigger") { peeking = true }.clearAndSetSemantics { contentDescription = "${match.opponentName}'s board" }
                .size(72.dp, (MATCH_BAR_HEIGHT - 16).dp).background(Color.Black.a(0.35f), shape).border(0.75.dp, Workshop.brass.a(0.4f), shape).padding(4.dp))
        }
        Lanes(match, setup)
    }
    if (peeking) ModalBottomSheet({ peeking = false }, containerColor = Workshop.soot, contentColor = Workshop.ash) {
        Column(Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, bottom = 24.dp), Arrangement.spacedBy(14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Placard("${match.opponentName}'s board", 22, modifier = Modifier.weight(1f))
                Txt(match.lanes.theirs.text, 15, color = Workshop.smoke)
            }
            match.theirBoard?.let { MiniBoard(it, Modifier.fillMaxWidth().height(320.dp)) }
        }
    }
}

@Composable
private fun Lanes(match: MatchCoordinator, setup: MatchSetup) {
    val lanes = match.lanes
    val leader = lanes.leader
    /** Who's just taken the lead, shown for a moment. */
    var lead by remember { mutableStateOf<MatchLanes.Leader?>(null) }
    OnChange(leader) { _, now -> if (now != MatchLanes.Leader.Level) lead = now }
    LaunchedEffect(lead) {
        delay(2500)
        lead = null
    }
    Feel(lead, Buzz.Medium) { _, now -> now == MatchLanes.Leader.Me }
    Feel(lead, Buzz.Warning) { _, now -> now == MatchLanes.Leader.Them }
    var givingUp by remember { mutableStateOf(false) }
    val (end, meaning) = when (setup.game.scoring) {
        MatchScoring.Race -> "Give up" to "${match.opponentName} wins if they finish."
        MatchScoring.Points -> "End game" to "Your score so far stands against ${match.opponentName}'s."
        MatchScoring.Words -> "End the match" to "That shows every word and ends the match for you both. The higher score wins."
    }

    Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(6.dp)) {
        Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
            AnimatedContent(lead, Modifier.weight(1f), transitionSpec = { (slideInVertically { it } + fadeIn()) togetherWith (slideOutVertically { -it } + fadeOut()) }, label = "lead") { ahead ->
                if (ahead == null) Placard("You v ${match.opponentName}", 17, maxLines = 1)
                else Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
                    val mine = ahead == MatchLanes.Leader.Me
                    val color = if (mine) Workshop.flame else Workshop.ash
                    Ic(if (mine) Sym.flame else Sym.alert, 18, color)
                    Txt(if (mine) "You're ahead!" else "${match.opponentName} takes the lead!", 15, color = color, weight = FontWeight.Bold, shrink = 0.7f)
                }
            }
            if (setup.game.scoring == MatchScoring.Race) match.startedAt?.let { Clock(it) }
            if (!match.myGameOver) TintedButton(end, Workshop.brass, size = 13) { givingUp = true }
        }
        RaceLane("You", lanes.mine, Workshop.flame, leader == MatchLanes.Leader.Me)
        RaceLane(match.opponentName, lanes.theirs, Library.rival.mix(Color.White, 0.35f), leader == MatchLanes.Leader.Them)
    }
    if (givingUp) Confirm("$end?", end, meaning, { givingUp = false }) { go { match.giveUp() } }
}

/** The match clock: from the start, on each phone. */
@Composable
private fun Clock(start: Double) {
    val seconds by produceState(now() - start, start) {
        while (true) {
            value = now() - start
            delay(1000 - ((value % 1) * 1000).toLong())
        }
    }
    Txt(formatDuration(seconds), 17, weight = FontWeight.SemiBold)
}

/** One player's lane: their name, a bar as full as they are far, and a few words on it. */
@Composable
private fun RaceLane(name: String, lane: MatchLanes.Lane, tint: Color, leading: Boolean) =
    Row(Modifier.clearAndSetSemantics { contentDescription = "$name: ${lane.text}${if (leading) ", ahead" else ""}" }, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        val fill by animateFloatAsState(lane.fill.toFloat(), spring(0.8f, 200f), label = "lane")
        Txt(name, 12, Modifier.width(52.dp), weight = if (leading) FontWeight.Bold else FontWeight.Medium, maxLines = 1)
        Box(Modifier.weight(1f).height(8.dp).background(Color.White.a(0.12f), CircleShape)) {
            if (lane.fill > 0) Box(Modifier.fillMaxWidth(fill.coerceIn(0f, 1f)).widthIn(min = 8.dp).fillMaxHeight()
                .glow(CircleShape, if (leading) tint.a(0.7f) else Color.Transparent, 4.dp).background(tint.gradient, CircleShape))
        }
        Txt(lane.text, 11, Modifier.width(92.dp), Workshop.smoke, align = TextAlign.End, shrink = 0.7f)
    }

@Composable
private fun Decided(match: MatchCoordinator, verdict: MatchVerdict, onLobby: () -> Unit, onLeave: () -> Unit) =
    Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp), Arrangement.spacedBy(8.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            when (verdict.result) {
                MatchVerdict.Result.Won -> Ic(Sym.trophy, 28, Workshop.flame)
                MatchVerdict.Result.Lost -> Ic(Sym.flag, 28, Workshop.smoke)
                MatchVerdict.Result.Draw -> Ic(Sym.equal, 28, Workshop.brass)
            }
            Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
                Placard(verdict.result.headline, 22)
                Txt(verdict.detail, 15, color = Workshop.smoke, maxLines = 2)
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) {
                if (match.opponentLeft) Txt("${match.opponentName} has gone.", 13, color = Workshop.smoke)
                else if (match.isHost) FilledButton("Next Game", Workshop.ember, Workshop.soot, icon = Sym.restart, onClick = onLobby)
                else Txt("${match.opponentName} picks the next game.", 13, color = Workshop.smoke)
            }
            TintedButton("Leave", Workshop.brass, onClick = onLeave)
        }
    }
