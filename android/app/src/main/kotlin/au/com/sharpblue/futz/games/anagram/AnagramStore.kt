package au.com.sharpblue.futz.games.anagram

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import au.com.sharpblue.futz.core.GameStore
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * Anagrams' screens' state: the front page, the puzzle in play, the order
 * the letters sit round the wheel, and what the last guess came to. Whether
 * a word counts is the engine's call.
 */
class AnagramStore(val service: AnagramService) : GameStore() {
    var catalog by mutableStateOf<AnagramCatalog?>(null)
        private set
    var game by mutableStateOf<AnagramGame?>(null)
        private set
    /** The letters' places round the wheel: `order[i]` is the index into `game.letters` of the letter in place `i`. */
    var order by mutableStateOf<List<Int>>(emptyList())
        private set
    /** What the last guess came to, for the line above the wheel. */
    var feedback by mutableStateOf<Feedback?>(null)
        private set
    /** The word just found, which the list scrolls to and lights up. */
    var lastFound by mutableStateOf<String?>(null)
        private set
    /** The last word found that isn't in the crossword. */
    var lastExtra by mutableStateOf<String?>(null)
        private set
    /** How big a new puzzle's crossword can be, from the size of the screen. */
    var gridLimits = GridLimits.phone

    // In a match (`game.versus`):
    /** The other player's name, for what they find. */
    var opponentName by mutableStateOf("Your opponent")
    /** A word found here, to tell the other phone. */
    var onFound: ((String) -> Unit)? = null
    /** The player ended the match, to tell the other phone. */
    var onEndMatch: (() -> Unit)? = null

    /**
     * The engine calls a match makes, one after another: a word the other
     * player found mustn't be overtaken by the answer to an earlier guess.
     */
    private val queue = Mutex()

    /** A plain class, so each is only equal to itself: that tells one guess from the next, even of the same word. */
    class Feedback(
        val word: String, val result: AnagramGuess,
        /** In a match, the other player found it (`result` is `Taken`). */
        val byOpponent: Boolean = false,
    )

    // MARK: Loading

    suspend fun load() {
        trying {
            // Before the catalog, which needs the dictionary: the game doesn't.
            val current = service.current()
            if (game?.id != current?.id) deal(current)
            catalog = service.catalog()
        }
    }

    /**
     * The game in progress, if there's one that isn't over: a puzzle being
     * played, or one just completed, waiting to be looked over before the
     * next is dealt.
     */
    val inProgress: AnagramGame? get() = game?.takeIf { !it.revealed }

    /** The puzzle's letters, in capitals. */
    val letters: String get() = game?.letters?.uppercase().orEmpty()

    /**
     * Deals the letters of a random word `length` long. With a `seed`, it's a
     * match: the same seed and `grid` deal the same puzzle on the other phone.
     */
    suspend fun start(length: Int, seed: ULong? = null, grid: GridLimits? = null) = replaceGame { service.newGame(length, grid ?: gridLimits, seed) }

    /** A puzzle from your own letters. */
    suspend fun enter(letters: String) = replaceGame { service.enter(letters, gridLimits) }

    private suspend fun replaceGame(make: suspend () -> AnagramGame): Boolean = whileBusy {
        deal(make())
        true
    } ?: false

    private fun deal(new: AnagramGame?) {
        game = new
        order = List(new?.letters?.length ?: 0) { it }
        feedback = null
        lastFound = null
        lastExtra = null
    }

    // MARK: Play

    fun shuffle() {
        if (order.size < 2) return
        val before = order
        while (order == before) order = order.shuffled()
    }

    /** A word traced on the wheel. A single letter (a tap, or a trace abandoned) is nothing. */
    suspend fun guess(word: String) {
        val game = game ?: return
        if (game.finished || word.length < 2) return
        val lower = word.lowercase()
        if (lower.length < (catalog?.minWord ?: 3)) {
            feedback = Feedback(word, AnagramGuess.TooShort)
            return
        }
        game.words.firstOrNull { it.word == lower }?.let {
            feedback = Feedback(word, if (it.taken) AnagramGuess.Taken else AnagramGuess.AlreadyFound)
            return
        }
        serially {
            val out = service.guess(lower)
            if (out.game.id != this.game?.id) return@serially
            this.game = out.game
            feedback = Feedback(word, out.result)
            // Found and kept: the puzzle wasn't over.
            val found = out.game.words.firstOrNull { it.word == lower }
            if (out.result == AnagramGuess.Found && found != null) {
                lastFound = lower
                if (!found.inGrid) lastExtra = lower
                if (out.game.versus && found.found) onFound?.invoke(lower)
            }
            // Completed: it stays to look over (and tap for definitions) till
            // the player asks for the next.
            if (out.game.completed && !out.game.versus) refresh()
        }
    }

    /** In a match, the other player found `word`. If it was found here too, the host (`winsTies`) keeps it. */
    suspend fun opponentFound(word: String, winsTies: Boolean) = serially {
        val before = game?.takeIf { it.versus } ?: return@serially
        val after = service.opponentFound(word, winsTies)
        if (after.id != before.id) return@serially
        game = after
        val lower = word.lowercase()
        fun taken(game: AnagramGame) = game.words.any { it.word == lower && it.taken }
        if (!taken(before) && taken(after)) {
            feedback = Feedback(word.uppercase(), AnagramGuess.Taken, byOpponent = true)
            if (lastFound == lower) lastFound = null
            if (lastExtra == lower) lastExtra = null
        }
    }

    /** Runs `op` once the engine calls before it are done. */
    private suspend fun serially(op: suspend () -> Unit) {
        queue.withLock { trying(op) }
    }

    private suspend fun refresh() {
        catalog = runCatching { service.catalog() }.getOrNull()
    }

    /** Once the crossword's complete and the player's ready, deals another puzzle of as many letters, with the score carried over. */
    suspend fun nextPuzzle() {
        val done = game?.takeIf { it.completed && !busy } ?: return
        whileBusy {
            val next = service.next(gridLimits)
            // Unless something else took the completed puzzle's place meanwhile.
            if (game?.id == done.id) deal(next)
        }
    }

    /** Shows the crossword's letter at (row, col), for a point a blank square of the words through it. */
    suspend fun showLetter(row: Int, col: Int) {
        if (game?.finished == false) trying { game = service.showLetter(row, col) }
    }

    /**
     * Shows every word and ends the game, for a point a blank square. In a
     * match, it ends the match for both (at no cost): `fromOpponent` if the
     * other player ended it.
     */
    suspend fun giveUp(fromOpponent: Boolean = false) = serially {
        val game = game?.takeIf { !it.finished } ?: return@serially
        this.game = service.giveUp()
        feedback = null
        if (!game.versus) refresh() else if (!fromOpponent) onEndMatch?.invoke()
    }
}
