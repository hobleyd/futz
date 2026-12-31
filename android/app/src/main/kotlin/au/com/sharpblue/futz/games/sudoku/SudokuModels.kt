package au.com.sharpblue.futz.games.sudoku

import kotlinx.serialization.Serializable

/** A solving rule (core/src/sudoku/technique.rs). */
@Serializable
data class RuleInfo(
    val id: String, val name: String, val tier: String, val tierName: String, val rank: Int, val summary: String, val explanation: String,
)

/**
 * A small worked example of a rule (core/src/sudoku/example.rs): a board
 * with just the digits and notes that matter, and the step the rule takes.
 */
@Serializable
data class RuleExample(val technique: RuleInfo, val cells: List<SudokuCell>, val step: Step, val caption: String) {
    @Serializable
    data class Step(
        /** `[cell, digit]` pairs. */
        val placements: List<List<Int>>,
        val eliminations: List<List<Int>>,
        /** The digits the pattern is about. */
        val digits: List<Int>,
        /** Houses: rows 0–8, columns 9–17, boxes 18–26. */
        val houses: List<Int>,
        /** The cells of the pattern. */
        val cells: List<Int>,
    )
}

@Serializable
data class RuleUse(val technique: RuleInfo, val count: Int)

@Serializable
data class SudokuCell(
    val value: Int, val given: Boolean, val notes: List<Int>,
    /** Shares its digit with a cell in the same row, column or box. */
    val conflict: Boolean,
)

/** A puzzle in play, as the engine reports it after every move. */
@Serializable
data class SudokuGame(
    val id: String, val puzzle: String,
    /** The hardest rule it needs; null when it needs more than Futz's rules. */
    val technique: RuleInfo? = null,
    val uses: List<RuleUse>,
    /** "bank", "generated" or "entered". */
    val source: String,
    val cells: List<SudokuCell>, val elapsed: Double, val hints: Int, val solved: Boolean, val canUndo: Boolean, val canRedo: Boolean,
    /** How many of each digit 1–9 are still to place. */
    val remaining: List<Int>,
) {
    /** Anything to clear: a digit or note the player has put in. */
    val canRestart: Boolean get() = !solved && cells.any { !it.given && (it.value != 0 || it.notes.isNotEmpty()) }
}

/**
 * What a hint says, from least to most revealing: `title` and `message`,
 * then `location` and `cells`, then `digitsText` (if any). Never an answer.
 */
@Serializable
data class SudokuHint(
    /** "technique", "mistake", "wrong_note", "stuck" or "solved". */
    val kind: String,
    val technique: RuleInfo? = null, val title: String, val message: String, val location: String, val cells: List<Int>, val digits: List<Int>,
    val digitsText: String? = null,
) {
    /** How many levels this hint can reveal. */
    val levels: Int get() = when {
        kind != "technique" -> if (location.isEmpty()) 1 else 2
        digitsText == null -> 2
        else -> 3
    }
}

@Serializable
data class SudokuHintResult(val hint: SudokuHint, val game: SudokuGame)

@Serializable
data class SudokuCatalog(val tiers: List<Tier>, val inProgress: Boolean) {
    @Serializable
    data class Rule(
        val technique: RuleInfo,
        /** Puzzles in the bank needing this rule. */
        val available: Int,
        val solved: Int,
        /** Solved without a hint. */
        val clean: Int,
        val bestSeconds: Double? = null,
    ) {
        val id: String get() = technique.id
    }

    @Serializable
    data class Tier(val tier: String, val name: String, val blurb: String, val rules: List<Rule>)
}

@Serializable
data class SudokuGrade(
    /** The hardest rule needed; null when the rules can't finish it. */
    val technique: RuleInfo? = null,
    val solvedByRules: Boolean, val uses: List<RuleUse>, val clues: Int,
)

/** A note that clashed with a digit in its row, column or box, so didn't go in. Each is its own, even of the same note. */
class NoteBlast(val cell: Int, val digit: Int)

sealed interface SudokuMove {
    data class Place(val cell: Int, val digit: Int) : SudokuMove
    data class Note(val cell: Int, val digit: Int) : SudokuMove
    data class Erase(val cell: Int) : SudokuMove
    data object Undo : SudokuMove
    /** Back to the puzzle as dealt: every entry and note cleared (undoable). */
    data object Restart : SudokuMove
    data object AutoNotes : SudokuMove
    /** Saves the time played, nothing else. */
    data object SaveTime : SudokuMove
}

/** Whether two cells share a row, column or box. */
fun sees(a: Int, b: Int) = a / 9 == b / 9 || a % 9 == b % 9 || (a / 27 == b / 27 && a % 9 / 3 == b % 9 / 3)
