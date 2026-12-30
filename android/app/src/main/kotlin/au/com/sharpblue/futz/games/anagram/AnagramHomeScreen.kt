package au.com.sharpblue.futz.games.anagram

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.history.PastGame
import au.com.sharpblue.futz.history.PastGamesRow
import au.com.sharpblue.futz.home.Navigator
import au.com.sharpblue.futz.home.Route

/** A new puzzle: a length to deal, or letters typed in. */
private sealed interface Pick {
    data class Length(val length: Int) : Pick
    data class Letters(val letters: String) : Pick
}

/** Anagrams' front page: carry on, pick how many letters, or type in your own letters to find every word in them. */
@Composable
fun AnagramHomeScreen(store: AnagramStore, navigator: Navigator) {
    /** Waiting on "lose the one in progress?". */
    var pending by remember { mutableStateOf<Pick?>(null) }
    var letters by rememberSaveable { mutableStateOf("") }
    LaunchedEffect(Unit) { store.load() }

    fun start(pick: Pick) = go {
        val started = when (pick) {
            is Pick.Length -> store.start(pick.length)
            is Pick.Letters -> store.enter(pick.letters)
        }
        if (!started) return@go
        if (pick is Pick.Letters) letters = ""
        navigator.open(Route.AnagramGame)
    }
    fun begin(pick: Pick) {
        if (store.inProgress != null) pending = pick else start(pick)
    }

    LibraryScreen({ Serif("Anagrams", 19, bold = true) }, navigator::back) {
        RoomReader { room ->
            // Not while the keyboard's up, which leaves less room than there'll be.
            val open = WindowInsets.ime.getBottom(androidx.compose.ui.platform.LocalDensity.current) > 0
            SideEffect { if (!open) store.gridLimits = AnagramLayout.gridLimits(room) }
            FrontPage(18.dp) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Ic(Sym.books, 46, Library.mahogany)
                    Serif("The Reading Room", 28, bold = true)
                    Serif("Find every word hidden in the letters. Quietly.", 16, Library.faded, italic = true, align = TextAlign.Center)
                }
                store.inProgress?.let { game ->
                    Bookmark("Return to your reading",
                        "${if (game.source == "entered") "Your letters" else "${game.letters.length} letters"} · ${game.gridFound} of ${game.gridTotal} shelved · ${count(game.score, "point")}") {
                        navigator.open(Route.AnagramGame)
                    }
                }
                PastGamesRow(PastGame.Anagram)
                Part("The card catalogue", "Open a drawer for the letters of a word that long, mixed up. Fill in the crossword of the words they make to finish; a word that's not in it scores double.") {
                    val catalog = store.catalog
                    if (catalog == null) CircularProgressIndicator(Modifier.align(Alignment.CenterHorizontally).padding(16.dp), Library.mahogany)
                    else Cabinet(catalog.lengths) { begin(Pick.Length(it)) }
                }
                Part("Request slip", store.catalog?.let { "Up to ${it.maxLetters} letters. The collection: Collins Scrabble Words, ${"%,d".format(it.dictionarySize)} volumes." }) {
                    RequestSlip(letters, store.catalog?.minWord ?: 3, { letters = it }) { begin(Pick.Letters(letters)) }
                }
            }
        }
        BusyOverlay(store.busy)
    }
    pending?.let { Confirm("Start a new puzzle?", "Start", "The puzzle you're part-way through will be lost.", { pending = null }) { start(it) } }
}

@Composable
private fun Part(title: String, note: String?, content: @Composable ColumnScope.() -> Unit) = Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        Serif(title.uppercase(), 13, Library.mahogany, bold = true, tracking = 2, modifier = Modifier.semantics { heading() })
        HorizontalDivider(Modifier.weight(1f), 0.75.dp, Library.gilt.a(0.5f))
    }
    content()
    note?.let { Serif(it, 14, Library.faded, italic = true) }
}

/** A library request slip: type the letters, hand it in. */
@Composable
private fun RequestSlip(letters: String, least: Int, onChange: (String) -> Unit, onSubmit: () -> Unit) {
    val focus = LocalFocusManager.current
    val enough = letters.count { it.isLetter() } >= least
    fun submit() {
        if (!enough) return
        focus.clearFocus()
        onSubmit()
    }
    Column(Modifier.fillMaxWidth().rotate(-0.6f).glow(RectangleShape, Library.ink.a(0.15f), 3.dp, 2.dp).background(rgb(0.98, 0.93, 0.80))
        .border(0.75.dp, Library.faded.a(0.3f)).drawBehind { drawLine(Library.stamp.a(0.6f), Offset(0f, 34 * density), Offset(size.width, 34 * density), 2 * density) }
        .padding(14.dp), Arrangement.spacedBy(14.dp)) {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) {
            Txt("REQUEST", 12, color = Library.stamp, family = Fonts.typewriter, tracking = 3)
            Txt("Form 7-A", 12, color = Library.faded, family = Fonts.typewriter)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Txt("Letters:", 15, color = Library.faded, family = Fonts.typewriter)
            Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
                BasicTextField(letters, onChange, Modifier.fillMaxWidth().semantics { contentDescription = "Your letters" }, singleLine = true,
                    textStyle = TextStyle(Library.ink, 20.sp, fontFamily = Fonts.typewriter), cursorBrush = SolidColor(Library.stamp),
                    keyboardOptions = KeyboardOptions(KeyboardCapitalization.Characters, autoCorrectEnabled = false, imeAction = ImeAction.Go),
                    keyboardActions = KeyboardActions { submit() }) { field ->
                    Box(Modifier.heightIn(min = 32.dp), Alignment.CenterStart) {
                        if (letters.isEmpty()) Txt("e.g. your Scrabble rack", 17, color = Library.faded.a(0.5f), family = Fonts.typewriter, maxLines = 1)
                        field()
                    }
                }
                HorizontalDivider(thickness = 0.75.dp, color = Library.faded.a(0.5f))
            }
        }
        LibraryButton("Find Every Word", Modifier.align(Alignment.End), enabled = enough) { submit() }
    }
}

/** A ribbon bookmark: where you left off. */
@Composable
private fun Bookmark(title: String, detail: String, onClick: () -> Unit) =
    Row(Modifier.fillMaxWidth().press(onClick = onClick).libraryCard().padding(14.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Ic(Sym.bookmark, 34, Library.stamp)
        Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
            Serif(title, 19, bold = true)
            Serif(detail, 15, Library.faded, italic = true)
        }
        Ic(Sym.book, 26, Library.mahogany)
    }

/** A wooden card-catalogue cabinet: a drawer for each length, two abreast. */
@Composable
private fun Cabinet(lengths: List<AnagramCatalog.Length>, onOpen: (Int) -> Unit) {
    val shape = RoundedCornerShape(6.dp)
    Column(Modifier.fillMaxWidth().glow(shape, Library.ink.a(0.35f), 6.dp, 4.dp).background(Library.wood, shape).border(1.dp, Color.Black.a(0.35f), shape).padding(10.dp),
        Arrangement.spacedBy(8.dp)) {
        for (pair in lengths.chunked(2)) Row(Modifier.height(IntrinsicSize.Max), Arrangement.spacedBy(8.dp)) {
            for (length in pair) Drawer(length, Modifier.weight(1f).fillMaxHeight()) { onOpen(length.length) }
            if (pair.size == 1) Spacer(Modifier.weight(1f))
        }
    }
}

/** A drawer front: a card in a brass label holder, and a brass pull. It slides out a little when it's pressed. */
@Composable
private fun Drawer(length: AnagramCatalog.Length, modifier: Modifier, onOpen: () -> Unit) {
    val shape = RoundedCornerShape(3.dp)
    val stats = if (length.played == 0) "unopened" else listOfNotNull("${length.played} read",
        if (length.completed > 0) "${length.completed} complete" else null, length.bestScore?.let { "best $it" }).joinToString(" · ")
    Column(modifier.press(scale = 1.04f, label = "start a puzzle of ${length.length} letters", onClick = onOpen)
        .background(vertical(rgb(0.62, 0.36, 0.20), rgb(0.47, 0.25, 0.13)), shape).border(1.dp, Color.Black.a(0.4f), shape)
        .padding(2.dp).border(0.75.dp, Color.White.a(0.12f), RoundedCornerShape(2.dp)).padding(vertical = 8.dp),
        Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 12.dp).background(Library.brass, RoundedCornerShape(2.dp)).padding(3.dp).background(Library.paper)
            .padding(horizontal = 4.dp, vertical = 5.dp), Arrangement.spacedBy(1.dp), Alignment.CenterHorizontally) {
            Serif("${length.length} letters", 17, bold = true, maxLines = 1)
            Serif(stats, 11, Library.faded, italic = true, shrink = 0.7f)
        }
        Box(Modifier.size(34.dp, 7.dp).glow(CircleShape, Color.Black.a(0.5f), 1.dp, 1.5.dp).background(Library.brass, CircleShape))
    }
}
