package au.com.sharpblue.futz.home

import android.content.Intent
import au.com.sharpblue.futz.BuildConfig
import au.com.sharpblue.futz.Stores
import au.com.sharpblue.futz.core.Celebration
import au.com.sharpblue.futz.core.Record
import au.com.sharpblue.futz.core.go
import au.com.sharpblue.futz.match.MatchGame
import au.com.sharpblue.futz.match.MatchSession
import kotlinx.coroutines.delay

/**
 * For screenshots and trying things in the emulator, in a debug build: what
 * the iOS app takes from its environment, this takes from what it's launched
 * with (`tools/android-debug.sh` or `adb shell am start -S -n
 * au.com.sharpblue.futz/.MainActivity -e FUTZ_DEBUG_LAB easy`).
 *
 * - `FUTZ_DEBUG_SUDOKU=<rule id>` starts a puzzle needing it (`list` opens the
 *   rule list); `FUTZ_DEBUG_NOTES=1` fills in the notes, and
 *   `FUTZ_DEBUG_HINT=<1–3>` asks for a hint to that level.
 * - `FUTZ_DEBUG_RULE=<rule id>` opens that rule's page.
 * - `FUTZ_DEBUG_ANAGRAM=<length or letters>`, then
 *   `FUTZ_DEBUG_GUESS=<word,word…>` guesses them and `FUTZ_DEBUG_DEFINE=<word>`
 *   opens its definition.
 * - `FUTZ_DEBUG_LAB=<level id>`, then `FUTZ_DEBUG_LAB_HINTS=<n>` follows that many hints.
 * - `FUTZ_DEBUG_BLOCKS=new`, then `FUTZ_DEBUG_BLOCKS_MOVES=<n>` plays that many
 *   pieces, each where it clears the most (`FUTZ_DEBUG_BLOCKS_UNTIL_CLEAR=1`
 *   stops after the first that clears a line).
 * - `FUTZ_DEBUG_HEXES=<level id>`, then `FUTZ_DEBUG_HEXES_MOVES=<n>` makes that
 *   many moves, each where the most piles on, and `FUTZ_DEBUG_HEXES_PICK=1`
 *   picks up a stack.
 * - `FUTZ_DEBUG_BUS=<start id>` (or `resume`), then `FUTZ_DEBUG_BUS_MOVES=<n>`
 *   sends that many buses, each one that suits the front of a queue if there is one.
 * - `FUTZ_DEBUG_ARROWS=<level id>`, then `FUTZ_DEBUG_ARROWS_TAPS=<n>` taps that
 *   many arrows, whichever comes first (so with misses among them).
 * - `FUTZ_DEBUG_MATCH=<game>` opens Head to Head, invites the first phone found
 *   and, once it's joined, starts that game: `anagram:<length>`,
 *   `sudoku:<rule id>`, `lab:<level id>`, `hexes:<level id>` or `blocks`.
 *   `join` accepts the first invitation instead. `FUTZ_DEBUG_MATCH_SEED` deals
 *   from that seed, `FUTZ_DEBUG_MATCH_NAME` names the phone,
 *   `FUTZ_DEBUG_MATCH_SEVER=1` loses the connection just before the game's
 *   picked, `FUTZ_DEBUG_MATCH_GUESS=<word,word…>` guesses those words in a
 *   match of Anagrams, a second apart, and `FUTZ_DEBUG_MATCH_HINTS=<n>` follows
 *   that many hints in a match of Mad Lab.
 *
 * Any game's front page is `list`. `FUTZ_DEBUG_RECORD=<size, 0–1>` lets off the
 * fireworks for a win that big.
 */
object DebugLaunch {
    private var words = emptyMap<String, String>()

    fun word(name: String): String? = words[name]

    private fun times(name: String) = word(name)?.toIntOrNull() ?: 0

    fun begin(intent: Intent?, stores: Stores) {
        val extras = intent?.extras
        if (!BuildConfig.DEBUG || extras == null) return
        words = extras.keySet().filter { it.startsWith("FUTZ_DEBUG_") }.mapNotNull { name -> extras.getString(name)?.let { name to it } }.toMap()
        if (words.isEmpty()) return
        go {
            stores.loading.await()
            stores.launch()
            word("FUTZ_DEBUG_RECORD")?.toDoubleOrNull()?.let {
                Celebration.beat(Record("New high score", "1240 points, up from 980 points. The old best stood for 3 weeks.", it))
                Celebration.leftGame()
            }
        }
    }

    private suspend fun Stores.launch() {
        /** Opens a game if `start` starts one, or else its front page. */
        suspend fun open(name: String, home: Route, game: Route, start: suspend (String) -> Boolean): Boolean {
            val arg = word("FUTZ_DEBUG_$name") ?: return false
            val started = arg != "list" && start(arg)
            navigator.path = if (started) listOf(home, game) else listOf(home)
            return started
        }
        word("FUTZ_DEBUG_MATCH")?.let { return playMatch(it) }
        word("FUTZ_DEBUG_RULE")?.let { id ->
            val rule = sudoku.catalog?.tiers?.flatMap { it.rules }?.firstOrNull { it.id == id }?.technique ?: return
            navigator.path = listOf(Route.Sudoku, Route.SudokuRule(rule))
        }
        if (open("SUDOKU", Route.Sudoku, Route.SudokuGame) { sudoku.start(it) }) {
            if (word("FUTZ_DEBUG_NOTES") == "1") sudoku.autoNotes()
            repeat(times("FUTZ_DEBUG_HINT")) { sudoku.askHint() }
        }
        if (open("ANAGRAM", Route.Anagram, Route.AnagramGame) { arg -> arg.toIntOrNull()?.let { anagram.start(it) } ?: anagram.enter(arg) }) {
            for (guess in word("FUTZ_DEBUG_GUESS").orEmpty().split(",").filter { it.isNotEmpty() }) {
                delay(600)
                anagram.guess(guess)
            }
        }
        if (open("LAB", Route.Lab, Route.LabGame) { lab.start(it) }) lab.followHints(times("FUTZ_DEBUG_LAB_HINTS"), 900)
        if (open("BLOCKS", Route.Blocks, Route.BlocksGame) { blocks.start() }) playBlocks()
        if (open("HEXES", Route.Hexes, Route.HexesGame) { hexes.start(it) }) playHexes()
        if (open("BUS", Route.Bus, Route.BusGame) { if (it == "resume") bus.inProgress != null else bus.start(it) }) playBuses()
        if (open("ARROWS", Route.Arrows, Route.ArrowsGame) { arrows.start(it) }) {
            var last = -1
            repeat(times("FUTZ_DEBUG_ARROWS_TAPS")) {
                delay(700)
                val left = arrows.game?.arrows.orEmpty()
                last = (left.firstOrNull { it.id > last } ?: left.firstOrNull() ?: return@repeat).id
                arrows.tap(last)
            }
        }
    }

    private suspend fun au.com.sharpblue.futz.games.lab.LabStore.followHints(n: Int, pause: Long) = repeat(n) {
        delay(pause)
        askHint()
        val from = hint?.from ?: return@repeat
        val to = hint?.to ?: return@repeat
        tap(from)
        tap(to)
    }

    private suspend fun Stores.playBlocks() {
        repeat(times("FUTZ_DEBUG_BLOCKS_MOVES")) {
            val game = blocks.game?.takeIf { !it.over } ?: return
            // The move that clears the most lines; the first that fits if none do.
            val (slot, at) = game.hand.flatMapIndexed { slot, piece ->
                if (piece == null) emptyList() else (0 until game.size * game.size).map { it / game.size to it % game.size }
                    .filter { (row, col) -> game.fits(piece.shape, row, col) }.map { slot to it }
            }.maxByOrNull { (slot, at) -> game.wouldClear(game.hand[slot]!!.shape, at.first, at.second).let { (rows, cols) -> rows.size + cols.size } } ?: return
            blocks.place(slot, at.first, at.second)
            if (word("FUTZ_DEBUG_BLOCKS_UNTIL_CLEAR") == "1" && blocks.lastClear != null) return
            delay(150)
        }
    }

    private suspend fun Stores.playHexes() {
        repeat(times("FUTZ_DEBUG_HEXES_MOVES")) {
            delay(1800)
            val game = hexes.game?.takeIf { !it.over } ?: return
            val empty = game.stacks.indices.filter { game.stacks[it].isEmpty() }
            // Clearing first, then whatever piles on most.
            val (from, to) = game.stacks.indices.flatMap { from -> empty.map { from to it } }.filter { game.top(it.first) != null }.maxByOrNull { (from, to) ->
                val (colour, run) = game.top(from)!!
                val gathered = game.neighbours(to).filter { it != from && game.top(it)?.first == colour }.sumOf { game.top(it)?.second ?: 0 }
                gathered + if (run + gathered >= game.clearAt) 100 else 0
            } ?: return
            hexes.tap(from)
            hexes.tap(to)
        }
        if (word("FUTZ_DEBUG_HEXES_PICK") == "1") {
            delay(1800)
            hexes.game?.stacks?.indexOfFirst { it.isNotEmpty() }?.takeIf { it >= 0 }?.let { hexes.tap(it) }
        }
    }

    private suspend fun Stores.playBuses() = repeat(times("FUTZ_DEBUG_BUS_MOVES")) {
        val game = bus.game?.takeIf { !it.over } ?: return@repeat
        val fronts = game.queues.mapNotNull { it.people.firstOrNull() }
        val heads = game.lanes.mapNotNull { it.firstOrNull() }
        val next = heads.firstOrNull { it.colour in fronts } ?: heads.firstOrNull() ?: return@repeat
        bus.send(next.id)
        bus.settled()
    }

    private suspend fun Stores.playMatch(arg: String) {
        word("FUTZ_DEBUG_MATCH_NAME")?.let { match.session.name = it }
        navigator.path = listOf(Route.Match)
        val session = match.session
        repeat(240) {
            if (match.opponent != null) return@repeat
            if (arg == "join") session.answer(true)
            else if (session.link == MatchSession.Link.Searching) session.nearby.firstOrNull()?.let(session::invite)
            delay(500)
        }
        if (arg != "join") {
            val level = arg.substringAfter(":", "")
            val game = when (arg.substringBefore(":")) {
                "anagram" -> MatchGame.Anagram(level.toIntOrNull() ?: 5)
                "sudoku" -> MatchGame.Sudoku(level, level)
                "lab" -> MatchGame.Lab(level, level)
                "hexes" -> MatchGame.Hexes(level, level)
                "blocks" -> MatchGame.Blocks
                else -> return
            }
            delay(1000)
            if (word("FUTZ_DEBUG_MATCH_SEVER") != null) session.debugSever()
            match.start(game, word("FUTZ_DEBUG_MATCH_SEED")?.toULongOrNull())
        }
        repeat(120) { if (match.startedAt == null) delay(500) }
        for (guess in word("FUTZ_DEBUG_MATCH_GUESS").orEmpty().split(",").filter { it.isNotEmpty() }) {
            delay(1000)
            match.anagram.guess(guess)
        }
        match.lab.followHints(times("FUTZ_DEBUG_MATCH_HINTS"), 1200)
    }
}
