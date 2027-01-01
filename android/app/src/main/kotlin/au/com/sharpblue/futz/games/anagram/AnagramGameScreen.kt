package au.com.sharpblue.futz.games.anagram

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.history.PastGame
import au.com.sharpblue.futz.history.PastGamesLink
import au.com.sharpblue.futz.home.DebugLaunch
import kotlinx.coroutines.delay

/** The space each part takes, for working out how big a crossword fits. */
object AnagramLayout {
    const val TRACE_HEIGHT = 44f
    const val SHELF_BAR_HEIGHT = 52f
    /** How wide the wheel's side of a wide screen is. */
    const val WHEEL_SIDE = 400f

    fun wheelHeight(room: Room) = if (room.roomy) 370f else 270f

    /**
     * How big a crossword fits on a page the size of `room` (the screen less
     * its bars) with space for the off-the-shelf bar and the wheel. On a
     * tablet, one that fits either way up, in squares as big as the space
     * deserves.
     */
    fun gridLimits(room: Room): GridLimits {
        if (!room.roomy) return fitting(room, 25f)
        return fitting(room, 36f).shared(fitting(Room(room.height, room.width), 36f)).shared(GridLimits(18, 14))
    }

    private fun fitting(room: Room, cell: Float): GridLimits {
        val width = room.width - 20 - 12 - if (room.wide) WHEEL_SIDE else 0f
        val height = room.height - SHELF_BAR_HEIGHT - 8 - 4 - 12 - 8 - if (room.wide) 0f else wheelHeight(room) + 8 + TRACE_HEIGHT
        return GridLimits(maxOf(8, (width / cell).toInt()), maxOf(4, (height / cell).toInt()))
    }
}

/**
 * Playing a puzzle: the crossword at the top, the words that didn't fit in
 * it below (worth double), the word being traced, and the wheel of letters.
 */
@Composable
fun AnagramGameScreen(store: AnagramStore, onBack: () -> Unit) {
    var traced by remember { mutableStateOf("") }
    var showFeedback by remember { mutableStateOf(false) }
    var givingUp by remember { mutableStateOf(false) }
    /** Showing the words off the shelf in place of the crossword. */
    var showingShelf by remember { mutableStateOf(false) }
    /** The arrow's down: the next square tapped shows its letter. */
    var picking by remember { mutableStateOf(false) }
    /** The word whose definition is showing. */
    var defining by remember { mutableStateOf<String?>(null) }
    var settled by remember { mutableStateOf(false) }
    val view = LocalView.current
    val versus = store.game?.versus == true
    val playing = store.game?.finished == false

    LaunchedEffect(Unit) {
        delay(600)
        settled = true
        DebugLaunch.word("FUTZ_DEBUG_DEFINE")?.let { delay(900); defining = it }
    }
    OnChange(store.feedback) { _, new ->
        if (new == null) {
            showFeedback = false
            return@OnChange
        }
        view.buzz(if (new.result == AnagramGuess.Found) Buzz.Success else if (new.byOpponent) Buzz.Light else Buzz.Warning)
        // A word just found goes where it is: the crossword, or off the
        // shelf, whichever's showing. Going back is up to the player. A
        // repeat or a miss only shows its message.
        if (new.result == AnagramGuess.Found) store.game?.words?.firstOrNull { it.word == new.word.lowercase() }?.let {
            showingShelf = !it.inGrid
            if (showingShelf) picking = false
        }
        showFeedback = true
        delay(1600)
        showFeedback = false
    }

    val end = if (versus) "End the match" else "Give up"
    LibraryScreen({ Title(store) }, onBack, listOf(
        MenuItem("Shuffle", Sym.shuffle, playing) { store.shuffle() },
        MenuItem(end, Sym.flag, playing) { givingUp = true },
    )) {
        val game = store.game
        if (game == null) Nothing("No puzzle", Sym.books)
        else RoomReader { room ->
            @Composable
            fun Page(modifier: Modifier) = CompositionLocalProvider(LocalSettled provides settled) {
                Page(store, game, room, showingShelf, picking, modifier, { defining = it }, { picking = !picking; if (picking) showingShelf = false }) {
                    picking = false
                    showingShelf = !showingShelf
                }
            }
            @Composable
            fun Desk() = Desk(store, game, room, onBack, trace = {
                TraceLine(store, traced, picking, showFeedback)
            }) { traced = it }
            if (room.wide) Row(Modifier.fillMaxSize().padding(bottom = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                Page(Modifier.weight(1f))
                Box(Modifier.width(AnagramLayout.WHEEL_SIDE.dp)) { Desk() }
            } else Column(Modifier.fillMaxSize()) {
                Page(Modifier.weight(1f))
                Comfortable(560.dp) { Desk() }
            }
        }
        if (picking && !playing) picking = false
    }
    defining?.let { DefinitionSheet(it, store.service) { defining = null } }
    if (givingUp) store.game?.let { Confirm("$end?", end, giveUpMessage(it, store.opponentName), { givingUp = false }) { go { store.giveUp() } } }
}

private fun giveUpMessage(game: AnagramGame, opponent: String): String {
    if (game.versus) return "That shows every word and ends the match for you both. The higher score wins: you have ${game.score}, $opponent ${game.opponentScore}."
    val ends = "That shows every word and ends the game."
    return when (game.blanks) {
        0 -> ends
        1 -> "$ends The blank square costs a point, leaving you ${game.score - 1}."
        else -> "$ends The ${game.blanks} blank squares cost a point each, leaving you ${game.score - game.blanks}."
    }
}

@Composable
private fun Title(store: AnagramStore) {
    val game = store.game
    Serif(if (game == null) "Anagrams" else if (game.source == "entered") "Your letters" else "${game.letters.length} letters", 18, bold = true, maxLines = 1)
    game ?: return
    val detail = if (game.versus) "${game.gridFound} of ${game.gridTotal} shelved · you ${game.score} · ${store.opponentName} ${game.opponentScore}"
    else "${if (game.puzzle > 1) "No. ${game.puzzle} · " else ""}${game.gridFound} of ${game.gridTotal} shelved · ${count(game.score, "point")}"
    Serif(detail, 13, Library.faded, italic = true, shrink = 0.7f)
}

/** The crossword or the words off the shelf, and the bar that swaps them. */
@Composable
private fun Page(
    store: AnagramStore, game: AnagramGame, room: Room, showingShelf: Boolean, picking: Boolean, modifier: Modifier,
    onDefine: (String) -> Unit, onPicker: () -> Unit, onShelf: () -> Unit,
) = Column(modifier.fillMaxHeight()) {
    val extras = remember(game) { game.words.filter { !it.inGrid } }
    val shelf = showingShelf && extras.isNotEmpty()
    // The words slide up over the crossword from its bottom edge, and back
    // down: cut off there, so they never cross the bar or wheel.
    AnimatedContent(shelf, Modifier.weight(1f).fillMaxWidth().clipToBounds(), transitionSpec = {
        (if (targetState) slideInVertically { it } togetherWith fadeOut() else fadeIn() togetherWith slideOutVertically { it })
            .apply { targetContentZIndex = if (targetState) 1f else 0f }
    }, contentAlignment = Alignment.TopCenter, label = "shelf") { onShelfNow ->
        Box(Modifier.fillMaxSize().padding(start = 10.dp, top = 4.dp, end = 10.dp, bottom = 6.dp)) {
            if (onShelfNow) WordList(extras, store.lastFound, Modifier.libraryCard(4.dp), onDefine)
            else CrosswordView(game.grid, store.lastFound, picking && !game.finished, if (room.roomy) 54f else 38f, Modifier.libraryCard(4.dp).padding(6.dp), onDefine) { row, col ->
                onPicker()
                go { store.showLetter(row, col) }
            }
        }
    }
    Row(Modifier.fillMaxWidth().padding(start = 10.dp, top = 2.dp, end = 10.dp).height(AnagramLayout.SHELF_BAR_HEIGHT.dp), Arrangement.spacedBy(8.dp)) {
        // In a match, letters can't be shown.
        if (!game.finished && !game.versus) LetterPicker(picking, onPicker)
        if (extras.isNotEmpty()) ShelfBar(game, extras, store.lastExtra, shelf, Modifier.weight(1f), onShelf)
    }
}

/** The word being traced and the wheel, or how it went once it's over: under the page, or beside it on a wide screen. */
@Composable
private fun Desk(store: AnagramStore, game: AnagramGame, room: Room, onDone: () -> Unit, trace: @Composable () -> Unit, onTrace: (String) -> Unit) =
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
        if (game.completed) {
            CompletedCard(game, store.busy, store.opponentName) { go { store.nextPuzzle() } }
        } else if (game.finished) {
            TheEnd()
            FinishedCard(game, { go { store.start(game.letters.length) } }, onDone)
        } else {
            Box(Modifier.fillMaxWidth().height(AnagramLayout.TRACE_HEIGHT.dp).padding(horizontal = 12.dp), Alignment.Center) { trace() }
            LetterWheel(store.letters, store.order, Modifier.padding(horizontal = 16.dp).widthIn(max = if (room.roomy) 420.dp else 320.dp).fillMaxWidth()
                .height(AnagramLayout.wheelHeight(room).dp), onTrace, { word -> go { store.guess(word) } }) { store.shuffle() }
            Spacer(Modifier.height(8.dp))
        }
    }

/** The word being traced, or what the last one came to. */
@Composable
private fun TraceLine(store: AnagramStore, traced: String, picking: Boolean, showFeedback: Boolean) {
    val feedback = store.feedback
    if (traced.isNotEmpty()) return Fixed { Serif(traced, 32, bold = true, tracking = 4, shrink = 0.5f) }
    val (icon, text, color) = when {
        picking -> Triple(Sym.pointer, "Tap a square to show its letter, for its cost", Library.mahogany)
        showFeedback && feedback != null -> Triple(when (feedback.result) {
            AnagramGuess.Found -> Sym.books
            AnagramGuess.AlreadyFound -> Sym.bookmark
            AnagramGuess.Taken -> Sym.person
            else -> Sym.hand
        }, message(store, feedback), if (feedback.result == AnagramGuess.Found) Library.leather else if (feedback.result == AnagramGuess.Taken) Library.rival else Library.stamp)
        else -> return
    }
    val found = !picking && feedback?.result == AnagramGuess.Found
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        Ic(icon, 20, color)
        Serif(text, 18, color, bold = found, italic = !found, shrink = 0.7f)
    }
}

private fun message(store: AnagramStore, f: AnagramStore.Feedback): String {
    val word = store.game?.words?.firstOrNull { it.word == f.word.lowercase() }
    return when (f.result) {
        AnagramGuess.Found -> "${f.word}, ${if (word?.inGrid == false) "off the shelf" else "shelved"}${word?.let { " · +${it.points}" } ?: ""}"
        AnagramGuess.AlreadyFound -> "${f.word} is already on the shelf"
        AnagramGuess.Taken -> if (f.byOpponent && word != null) "${store.opponentName} shelved ${f.word} · +${word.points}" else "${store.opponentName} shelved ${f.word} first"
        AnagramGuess.TooShort -> "Shh! At least ${store.catalog?.minWord ?: 3} letters"
        AnagramGuess.NotTheLetters -> "${f.word} isn't in these letters"
        AnagramGuess.NotAWord -> "Shh! No ${f.word} in the catalogue"
    }
}

/**
 * The arrow: press it, then tap a square in the crossword to see its letter,
 * for a point a blank square of the words through it. It stays down until
 * you've picked one, or press it again.
 */
@Composable
private fun LetterPicker(active: Boolean, onTap: () -> Unit) {
    val view = LocalView.current
    val scale by animateFloatAsState(if (active) 0.95f else 1f, label = "picker")
    val shape = RoundedCornerShape(6.dp)
    Box(Modifier.width(AnagramLayout.SHELF_BAR_HEIGHT.dp).fillMaxHeight()
        .press(label = "show a letter: then tap a square in the crossword, for a point a blank square of the words through it") { view.buzz(Buzz.Selection); onTap() }
        .semantics { contentDescription = "Show a letter"; stateDescription = if (active) "On" else "Off" }
        .graphicsLayer { scaleX = scale; scaleY = scale }
        .then(if (active) Modifier.background(Library.leather, shape).border(2.dp, androidx.compose.ui.graphics.Color.Black.a(0.35f), shape) else Modifier.libraryCard()), Alignment.Center) {
        Ic(Sym.pointer, 24, if (active) Library.paper else Library.mahogany)
    }
}

/**
 * The way to the words that aren't in the crossword: the last one found and
 * how many there are. Tapped, it shows them all in the crossword's place;
 * tapped again, it goes back to the crossword.
 */
@Composable
private fun ShelfBar(game: AnagramGame, extras: List<AnagramGame.Word>, latest: String?, showingShelf: Boolean, modifier: Modifier, onTap: () -> Unit) =
    Row(modifier.fillMaxHeight().press(label = if (showingShelf) "show the crossword" else "show every word that isn't in the crossword", onClick = onTap)
        .libraryCard().padding(horizontal = 14.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Ic(if (showingShelf) Sym.blocks else Sym.books, 24, Library.mahogany)
        Column(Modifier.weight(1f), Arrangement.spacedBy(1.dp)) {
            Serif(if (showingShelf) "BACK TO THE CROSSWORD" else "OFF THE SHELF", 12, Library.mahogany, bold = true, tracking = 1.5, shrink = 0.7f)
            AnimatedContent(if (showingShelf) null else extras.firstOrNull { it.word == latest && latest != null }, transitionSpec = {
                (slideInVertically { it } + fadeIn()) togetherWith (slideOutVertically { -it } + fadeOut())
            }, contentKey = { it?.word }, label = "latest") { word ->
                if (word != null) Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Serif(word.word.orEmpty().uppercase(), 16, Library.leather, bold = true, maxLines = 1)
                    Serif("+${word.points}", 14, Library.gilt, italic = true)
                } else Serif(if (showingShelf) "These words score double" else "Each one scores double", 14, Library.faded, italic = true, shrink = 0.8f)
            }
        }
        Column(horizontalAlignment = Alignment.End) {
            Serif(if (showingShelf) "${game.gridFound} of ${game.gridTotal}" else "${extras.count { it.found || it.taken }} of ${extras.size}", 17, bold = true, maxLines = 1)
            Serif(if (showingShelf) "shelved" else "found", 11, Library.faded, italic = true)
        }
        Ic(if (showingShelf) Sym.chevronDown else Sym.chevronUp, 20, Library.faded)
    }

/** How a puzzle went, on a card. */
@Composable
private fun ResultCard(title: String, detail: String, content: @Composable ColumnScope.() -> Unit) =
    Column(Modifier.padding(16.dp).fillMaxWidth().libraryCard(8.dp).verticalScroll(rememberScrollState()).padding(16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
        Serif(title, 24, bold = true)
        Serif(detail, 16, Library.leather, bold = true)
        content()
    }

/** Every word in the crossword found: the score so far, and the way on to the next puzzle once you've looked the words over. */
@Composable
private fun CompletedCard(game: AnagramGame, busy: Boolean, opponent: String, onNext: () -> Unit) = Box {
    ResultCard("Every volume shelved!", if (game.versus) "You ${game.score} · $opponent ${game.opponentScore}"
        else "${count(game.score, "point")} so far · ${game.found} of ${game.total} words") {
        SourceWord(game)
        Serif("Tap a word for its definition", 14, Library.faded, italic = true)
        if (!game.versus) LibraryButton("Next ${game.letters.length} Letters", Modifier.padding(top = 6.dp), enabled = !busy, busy = busy, onClick = onNext)
    }
    val stamp = Library.stamp.a(0.8f)
    Box(Modifier.align(Alignment.TopEnd).padding(end = 22.dp, top = 6.dp).rotate(12f).border(1.5.dp, stamp, RoundedCornerShape(3.dp)).padding(horizontal = 6.dp, vertical = 2.dp)) {
        Serif("COMPLETE", 13, stamp, bold = true, tracking = 2)
    }
}

/** "The letters spell" the word they were dealt from, in capitals. */
@Composable
private fun SourceWord(game: AnagramGame) = game.sourceWord?.let { word ->
    Row {
        Serif("The letters spell ", 16, Library.faded, italic = true)
        Serif(word.uppercase(), 16, Library.faded, bold = true)
    }
}

/** Given up: the game's over. */
@Composable
private fun FinishedCard(game: AnagramGame, onAnother: () -> Unit, onDone: () -> Unit) =
    ResultCard("You shelved ${game.gridFound} of ${game.gridTotal}",
        "${count(game.score, "point")}${if (game.puzzle > 1) " · ${game.puzzle - 1} complete" else ""} · ${game.found} of ${game.total} words") {
        if (game.blanks > 0 && !game.versus) Serif("Less ${game.blanks} for the blank ${if (game.blanks == 1) "square" else "squares"}", 14, Library.faded, italic = true)
        SourceWord(game)
        if (game.found < game.total) Serif("The words in red were overdue.", 14, Library.stamp, italic = true)
        if (!game.versus) Row(Modifier.padding(top = 6.dp), Arrangement.spacedBy(8.dp)) {
            if (game.source == "dealt") LibraryButton("Another ${game.letters.length} Letters", onClick = onAnother)
            LibraryButton("Done", prominent = false, onClick = onDone)
        }
        PastGamesLink(PastGame.Anagram)
    }
