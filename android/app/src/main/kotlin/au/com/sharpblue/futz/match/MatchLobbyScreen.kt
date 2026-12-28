package au.com.sharpblue.futz.match

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.games.anagram.AnagramLayout
import au.com.sharpblue.futz.home.Navigator
import au.com.sharpblue.futz.home.Workshop
import au.com.sharpblue.futz.home.WorkshopBackground

/**
 * Head to head: find another phone nearby with this screen open, invite it (or
 * accept its invitation), then the host picks a game and both play it at once.
 */
@Composable
fun MatchLobbyScreen(match: MatchCoordinator, navigator: Navigator) {
    val session = match.session
    LaunchedEffect(Unit) { match.enterLobby() }
    GameScreen(true, Workshop.ash, Workshop.brass, { WorkshopBackground() }, navigator::back, { Placard("Head to Head", 19) }) {
        RoomReader { room ->
            // The space a game gets, less the match bar: how big a crossword fits.
            SideEffect { match.gridLimits = AnagramLayout.gridLimits(Room(room.width, room.height - MATCH_BAR_HEIGHT)) }
            FrontPage(18.dp) {
                Column(Modifier.padding(top = 8.dp), Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
                    Ic(Sym.people, 42, Workshop.brass)
                    Placard("Idle hands, in pairs.", 24)
                    Txt("Play someone nearby on the same game at the same moment. Both of you open this screen.", 15, color = Workshop.smoke, align = TextAlign.Center)
                }
                val peer = session.opponent
                if (peer == null) {
                    NameField(session)
                    Nearby(session)
                } else {
                    OpponentCard(match)
                    if (match.opponent == null) CircularProgressIndicator()
                    else if (match.isHost) GamePicker(match)
                    else Column(Modifier.fillMaxWidth().padding(vertical = 30.dp), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
                        CircularProgressIndicator()
                        Placard(if (match.starting) "Dealing…" else "Waiting for ${match.opponentName} to pick a game", 18, Workshop.smoke, FontWeight.Normal, italic = true)
                    }
                }
            }
        }
        session.invitation?.let { asked ->
            AlertDialog(
                onDismissRequest = { session.answer(false) },
                title = { Text("${asked.peer.displayName} wants to play") },
                text = { Text("They'll pick the game.") },
                confirmButton = { TextButton({ session.answer(true) }) { Text("Play") } },
                dismissButton = { TextButton({ session.answer(false) }) { Text("Not now", color = MaterialTheme.colorScheme.onSurface) } },
            )
        }
        match.error?.let { Alert("Couldn't start", it) { match.error = null } }
    }
}

/** Words on the workshop's wall. */
@Composable
internal fun Placard(text: String, size: Number, color: Color = Workshop.ash, weight: FontWeight = FontWeight.Bold, italic: Boolean = false, modifier: Modifier = Modifier, maxLines: Int = 2) =
    Txt(text, size, modifier, color, Fonts.didone, weight, italic, maxLines = maxLines)

/** Charred wood with a brass edge, as the home page's cards. */
private fun Modifier.workshopCard(): Modifier {
    val shape = RoundedCornerShape(14.dp)
    return background(diagonal(Workshop.char.a(0.92f), Workshop.soot.a(0.92f)), shape).border(1.dp, Workshop.brass.a(0.3f), shape)
}

@Composable
private fun SectionLabel(text: String) = Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
    Txt(text.uppercase(), 12, color = Workshop.brass, weight = FontWeight.SemiBold, tracking = 2)
    Box(Modifier.weight(1f).height(0.75.dp).background(Workshop.brass.a(0.35f)))
}

@Composable
private fun NameField(session: MatchSession) = Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(6.dp)) {
    val focus = LocalFocusManager.current
    SectionLabel("Your name")
    Row(Modifier.fillMaxWidth().workshopCard().padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
        BasicTextField(session.name, { session.name = it }, Modifier.weight(1f).semantics { contentDescription = "Your name" },
            textStyle = TextStyle(Workshop.ash, 20.sp, fontFamily = Fonts.didone), singleLine = true, cursorBrush = SolidColor(Workshop.brass),
            keyboardOptions = KeyboardOptions(KeyboardCapitalization.Words, autoCorrectEnabled = false, imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions {
                focus.clearFocus()
                // A new name shows once looking starts again.
                session.stop()
                session.startSearching()
            })
        Ic(Sym.pencil, 20, Workshop.smoke)
    }
    Txt("What others nearby see.", 12, color = Workshop.smoke)
}

@Composable
private fun Nearby(session: MatchSession) = Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) {
    SectionLabel("Nearby")
    if (session.nearby.isEmpty() && session.link !is MatchSession.Link.Connecting && session.link !is MatchSession.Link.Inviting) {
        Row(Modifier.fillMaxWidth().workshopCard().padding(16.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            Spinner()
            Txt("Looking for others nearby with this screen open…", 15, color = Workshop.smoke)
        }
    }
    for (peer in session.nearby) Row(Modifier.fillMaxWidth().workshopCard().padding(16.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Ic(Sym.phone, 26, Workshop.brass)
        Placard(peer.displayName, 19, modifier = Modifier.weight(1f))
        // How an invitation to it is going.
        val status = when (session.link) {
            MatchSession.Link.Connecting(peer) -> "Connecting…"
            MatchSession.Link.Inviting(peer) -> "Asking…"
            else -> null
        }
        if (status == null) FilledButton("Invite", Workshop.ember, Workshop.soot, enabled = session.link == MatchSession.Link.Searching) { session.invite(peer) }
        else {
            Spinner()
            Txt(status, 15, color = Workshop.smoke)
        }
    }
    session.problem?.let {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Ic(Sym.warning, 17, Workshop.flame)
            Txt(it, 13, color = Workshop.flame)
        }
    }
    Txt("Android phones, iPhones and iPads find each other on the same Wi-Fi. Some public and guest networks keep phones apart: one phone's hotspot does as well.", 12, color = Workshop.smoke)
}

@Composable
private fun Spinner() = CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)

@Composable
private fun OpponentCard(match: MatchCoordinator) = Row(Modifier.fillMaxWidth().workshopCard().padding(16.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
    Ic(Sym.account, 42, Workshop.flame)
    Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
        Placard("Playing ${match.opponentName}", 21)
        Txt(if (match.session.reconnecting) "Reconnecting…" else if (match.isHost) "You pick the games." else "${match.opponentName} picks the games.", 15, color = Workshop.smoke)
    }
    TintedButton("Leave", Workshop.brass) {
        match.leave()
        match.session.startSearching()
    }
}

/** A level to pick, under a heading if it's the first of a group. */
private class Choice(val name: String, val game: MatchGame, val heading: String? = null)

/** The host's pick of game. Each game lists its levels; picking one starts the match on both phones. */
@Composable
private fun GamePicker(match: MatchCoordinator) = Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp)) {
    val play = { game: MatchGame -> go { match.start(game) }; Unit }
    val busy = match.starting
    SectionLabel("Pick a game")
    PickRow("Anagrams", Sym.books, rgb(0.64, 0.52, 0.37), "The same letters. A word goes to whoever finds it first. Most points wins.", busy,
        (4..10).map { Choice("$it letters", MatchGame.Anagram(it)) }, play)
    PickRow("Hexes", Sym.hexagon, rgb(0.40, 0.22, 0.68), "Clear the board. First to finish wins.", busy,
        match.hexes.catalog?.levels.orEmpty().map { Choice(it.level.name, MatchGame.Hexes(it.level.id, it.level.name)) }, play)
    PickRow("Mad Lab", Sym.testtube, rgb(0.20, 0.78, 0.35), "Sort every flask. First to finish wins.", busy,
        match.lab.catalog?.levels.orEmpty().map { Choice(it.level.name, MatchGame.Lab(it.level.id, it.level.name)) }, play)
    PickRow("Sudoku", Sym.root, rgb(0.16, 0.30, 0.26), "A puzzle needing the rule you pick. First to finish wins.", busy,
        match.sudoku.catalog?.tiers.orEmpty().flatMap { tier ->
            tier.rules.filter { it.available > 0 }.mapIndexed { i, rule ->
                Choice(rule.technique.name, MatchGame.Sudoku(rule.technique.id, rule.technique.name), tier.name.takeIf { i == 0 })
            }
        }, play)
    PickRow("Toy Blocks", Sym.blocks, rgb(0.93, 0.30, 0.27), "The same pieces to start. Highest score when you're both out of room wins.", busy,
        listOf(Choice("Play", MatchGame.Blocks)), play)
}

/** A game to pick, with a menu of its levels. */
@Composable
private fun PickRow(name: String, icon: ImageVector, tint: Color, rule: String, busy: Boolean, choices: List<Choice>, onPick: (MatchGame) -> Unit) = Box {
    var open by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().press(!busy) { open = true }.workshopCard().padding(12.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Box(Modifier.size(44.dp).background(tint.gradient, RoundedCornerShape(10.dp)), Alignment.Center) { Ic(icon, 26, Color.White) }
        Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
            Placard(name, 20)
            Txt(rule, 13, color = Workshop.smoke)
        }
        Ic(Sym.unfold, 22, Workshop.brass.a(0.8f))
    }
    DropdownMenu(open, { open = false }) {
        for (choice in choices) {
            choice.heading?.let { Txt(it, 13, Modifier.padding(horizontal = 12.dp, vertical = 8.dp), Workshop.brass, weight = FontWeight.SemiBold) }
            DropdownMenuItem({ Text(choice.name) }, { open = false; onPick(choice.game) })
        }
    }
}
