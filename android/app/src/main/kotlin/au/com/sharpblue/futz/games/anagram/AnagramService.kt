package au.com.sharpblue.futz.games.anagram

import au.com.sharpblue.futz.core.EngineCalling
import au.com.sharpblue.futz.core.EngineError
import au.com.sharpblue.futz.core.ask
import au.com.sharpblue.futz.core.tell

/** Everything Anagrams asks of the engine, typed, so the store can be tested against a fake. */
interface AnagramService {
    suspend fun catalog(): AnagramCatalog
    suspend fun current(): AnagramGame?
    /**
     * `grid` is the most cells the crossword can be across and down. With a
     * `seed`, it's a match: the same seed and grid deal the same puzzle on
     * any phone, and the other player's words come in by `opponentFound`.
     */
    suspend fun newGame(length: Int, grid: GridLimits, seed: ULong? = null): AnagramGame
    suspend fun enter(letters: String, grid: GridLimits): AnagramGame
    suspend fun guess(word: String): AnagramGuessResult
    /** Shows the crossword's letter at (row, col), for a point a blank square of the words through it. */
    suspend fun showLetter(row: Int, col: Int): AnagramGame
    /** Once the crossword's complete, another puzzle of as many letters, with the score carried over. */
    suspend fun next(grid: GridLimits): AnagramGame
    /** Shows every word and ends the game, for a point a blank square. */
    suspend fun giveUp(): AnagramGame
    /** In a match, the other player found `word`. If both found it, the phone that `winsTies` (the host) keeps it. */
    suspend fun opponentFound(word: String, winsTies: Boolean): AnagramGame
    suspend fun abandon()
    suspend fun define(word: String): WordDefinition
}

/**
 * `AnagramService` over the Rust engine (`anagram.*` in core/src/api/anagram.rs).
 * `dictionary` gives the path of dict.db, the word list and the definitions,
 * or null if this build hasn't got it.
 */
class EngineAnagramService(private val engine: EngineCalling, private val dictionary: suspend () -> String?) : AnagramService {
    private suspend fun dictionaryArg() =
        "dictionary" to (dictionary() ?: throw EngineError(null, "This build of Futz has no dictionary."))

    override suspend fun catalog(): AnagramCatalog = engine.ask("anagram.catalog", dictionaryArg())
    override suspend fun current(): AnagramGame? = engine.ask("anagram.current")
    override suspend fun newGame(length: Int, grid: GridLimits, seed: ULong?): AnagramGame =
        if (seed == null) engine.ask("anagram.new", "length" to length, "cols" to grid.cols, "rows" to grid.rows, dictionaryArg())
        else engine.ask("anagram.new", "length" to length, "cols" to grid.cols, "rows" to grid.rows, "seed" to seed, "versus" to true, dictionaryArg())
    override suspend fun enter(letters: String, grid: GridLimits): AnagramGame =
        engine.ask("anagram.enter", "letters" to letters, "cols" to grid.cols, "rows" to grid.rows, dictionaryArg())
    override suspend fun guess(word: String): AnagramGuessResult = engine.ask("anagram.guess", "word" to word)
    override suspend fun showLetter(row: Int, col: Int): AnagramGame = engine.ask("anagram.show_letter", "row" to row, "col" to col)
    override suspend fun next(grid: GridLimits): AnagramGame = engine.ask("anagram.next", "cols" to grid.cols, "rows" to grid.rows, dictionaryArg())
    override suspend fun giveUp(): AnagramGame = engine.ask("anagram.give_up")
    override suspend fun opponentFound(word: String, winsTies: Boolean): AnagramGame =
        engine.ask("anagram.opponent_found", "word" to word, "wins_ties" to winsTies)
    override suspend fun abandon() = engine.tell("anagram.abandon")
    override suspend fun define(word: String): WordDefinition = engine.ask("anagram.define", "word" to word, dictionaryArg())
}
