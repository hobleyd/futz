package au.com.sharpblue.futz.home

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import au.com.sharpblue.futz.core.LocalReduceMotion
import au.com.sharpblue.futz.games.sudoku.RuleInfo
import au.com.sharpblue.futz.history.PastGame

sealed interface Route {
    data object Sudoku : Route
    data object SudokuGame : Route
    data object SudokuEnter : Route
    data class SudokuRule(val rule: RuleInfo) : Route
    data object Anagram : Route
    data object AnagramGame : Route
    data object Lab : Route
    data object LabGame : Route
    data object Blocks : Route
    data object BlocksGame : Route
    data object Hexes : Route
    data object HexesGame : Route
    data object Bus : Route
    data object BusGame : Route
    data object Arrows : Route
    data object ArrowsGame : Route
    /** How your past games of one went. */
    data class History(val game: PastGame) : Route
    /** Head to head: finding another phone, and picking a game. */
    data object Match : Route
    data object MatchGame : Route
}

/**
 * The screens on top of the home screen, the last on show. A path, so a
 * screen can replace what's under it (e.g. typing in a puzzle, then playing it).
 */
class Navigator {
    var path by mutableStateOf<List<Route>>(emptyList())

    /** Opens a screen on top, unless it's already there (a second tap on a button, say). */
    fun open(route: Route) {
        if (path.lastOrNull() != route) path = path + route
    }

    fun back() {
        path = path.dropLast(1)
    }
}

/** Shows the top of the path (null: the home screen), sliding between screens. */
@Composable
fun NavigationStack(navigator: Navigator, back: () -> Unit = navigator::back, screen: @Composable (Route?) -> Unit) {
    val still = LocalReduceMotion.current
    val saved = rememberSaveableStateHolder()
    val seen = remember { mutableSetOf<List<Route>>() }
    BackHandler(navigator.path.isNotEmpty(), back)
    AnimatedContent(navigator.path, transitionSpec = {
        val forward = targetState.size >= initialState.size
        if (still) return@AnimatedContent EnterTransition.None togetherWith ExitTransition.None
        val (incoming, outgoing) = if (forward) 1 to -1 else -1 to 1
        (slideInHorizontally(tween(320)) { it * incoming / if (forward) 1 else 4 } + fadeIn(tween(220))) togetherWith
            (slideOutHorizontally(tween(320)) { it * outgoing / if (forward) 4 else 1 } + fadeOut(tween(320)))
    }, label = "screen") { path ->
        saved.SaveableStateProvider(path.toString()) { screen(path.lastOrNull()) }
    }
    // A screen left by going back starts afresh next time.
    LaunchedEffect(navigator.path) {
        val now = navigator.path
        seen += now
        for (old in seen.filter { it != now && now.take(it.size) != it }) {
            saved.removeState(old.toString())
            seen -= old
        }
    }
}
