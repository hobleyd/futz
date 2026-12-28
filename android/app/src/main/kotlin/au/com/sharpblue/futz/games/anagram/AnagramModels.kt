package au.com.sharpblue.futz.games.anagram

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** Anagrams' front page (`anagram.catalog`): the lengths you can pick and how you've done at each. */
@Serializable
data class AnagramCatalog(
    val lengths: List<Length>, val inProgress: Boolean, val dictionarySize: Int,
    /** Words shorter than this don't count. */
    val minWord: Int,
    val maxLetters: Int,
) {
    @Serializable
    data class Length(
        val length: Int,
        /** Puzzles finished, by finding every word or showing them. */
        val played: Int,
        /** Finished by finding every word in the crossword. */
        val completed: Int,
        /** The highest score, if there's been one. */
        val bestScore: Int? = null,
    )
}

/**
 * A puzzle (core/src/anagram/game.rs): the letters, a slot for every word
 * they make (shortest first), and as many of them as fit laid out as a
 * crossword. Finding every word in the crossword completes it, and the game
 * goes on to another with the score carried over; giving up ends the game.
 */
@Serializable
data class AnagramGame(
    val id: String, val letters: String,
    /** "dealt" or "entered". */
    val source: String,
    /** The word the letters came from, once the puzzle's over. */
    val sourceWord: String? = null,
    val words: List<Word>, val found: Int, val total: Int, val grid: Grid,
    /** Words in the crossword found, and how many there are. */
    val gridFound: Int, val gridTotal: Int,
    /**
     * The game's: what's carried over plus this puzzle's. Can go below
     * nothing: each letter shown costs a point a blank square of the words
     * through it, and giving up a point a blank square.
     */
    val score: Int,
    /** The score from the puzzles completed before this one. */
    val carried: Int,
    /** Which puzzle of the game this is, from 1. */
    val puzzle: Int,
    /** Squares in the crossword still blank: giving up costs a point each. */
    val blanks: Int,
    /** The puzzle's over: completed (the game goes on) or given up. */
    val finished: Boolean,
    /** Every word in the crossword found: on to the next puzzle. */
    val completed: Boolean,
    /** Given up: the game's over. */
    val revealed: Boolean,
    /** A match against another phone: the other player's words are `taken`, and letters can't be shown. */
    val versus: Boolean = false,
    /** In a match, what the other player's words score. */
    val opponentScore: Int = 0,
) {
    @Serializable
    data class Word(
        val length: Int,
        /** Once found, or once the puzzle's over. */
        val word: String? = null,
        val found: Boolean, val inGrid: Boolean,
        /** A point a letter, two if it isn't in the crossword. */
        val points: Int,
        /** In a match, found by the other player. */
        val taken: Boolean = false,
    )

    /** A word in the crossword. */
    @Serializable
    data class Entry(
        val row: Int, val col: Int, val across: Boolean, val length: Int, val word: String? = null, val found: Boolean, val taken: Boolean = false,
    ) {
        /** Each letter's (row, col). */
        val cells: List<Pair<Int, Int>> get() = List(length) { if (across) row to col + it else row + it to col }
    }

    /** A letter the player paid to see. */
    @Serializable
    data class Shown(val row: Int, val col: Int, val letter: String)

    @Serializable
    data class Grid(val rows: Int, val cols: Int, val entries: List<Entry>, val shown: List<Shown>) {
        /**
         * What showing the letter at (row, col) costs: the squares still
         * blank in each word through it, added up (as
         * core/src/anagram/game.rs works it out).
         */
        fun cost(row: Int, col: Int): Int {
            val known = knownSquares
            return entries.filter { (row to col) in it.cells }.sumOf { blanks(it, known) }
        }

        /** The squares with a letter showing, each as row * cols + col. */
        val knownSquares: Set<Int>
            get() = (entries.filter { it.word != null }.flatMap { it.cells }.map { (r, c) -> r * cols + c } + shown.map { it.row * cols + it.col }).toSet()

        /** How many of `entry`'s squares aren't in `known`. */
        fun blanks(entry: Entry, known: Set<Int>): Int = entry.cells.count { (r, c) -> r * cols + c !in known }
    }
}

/** What the engine made of a guess. */
@Serializable
enum class AnagramGuess {
    @SerialName("found") Found,
    @SerialName("already_found") AlreadyFound,
    /** In a match, the other player found it first. */
    @SerialName("taken") Taken,
    @SerialName("too_short") TooShort,
    @SerialName("not_the_letters") NotTheLetters,
    @SerialName("not_a_word") NotAWord,
}

@Serializable
data class AnagramGuessResult(val result: AnagramGuess, val game: AnagramGame)

/**
 * What a word means (core/src/anagram/definitions.rs): its own meanings, and
 * the words it's a form of ("Plural of ROUND") with theirs.
 */
@Serializable
data class WordDefinition(val word: String, val senses: List<Sense>, val links: List<Link>) {
    @Serializable
    data class Sense(val text: String, val examples: List<String>)

    @Serializable
    data class Link(val relation: String, val note: String? = null, val definition: WordDefinition)

    val isEmpty: Boolean get() = senses.isEmpty() && links.isEmpty()
}

/** The most cells a puzzle's crossword can be across and down: what fits on the screen. */
@Serializable
data class GridLimits(val cols: Int, val rows: Int) {
    /** What fits on both of two screens. */
    fun shared(other: GridLimits) = GridLimits(minOf(cols, other.cols), minOf(rows, other.rows))

    companion object {
        val phone = GridLimits(14, 10)
    }
}
