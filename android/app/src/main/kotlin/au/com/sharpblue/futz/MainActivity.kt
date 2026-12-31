package au.com.sharpblue.futz

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import au.com.sharpblue.futz.core.Alert
import au.com.sharpblue.futz.core.Celebration
import au.com.sharpblue.futz.core.CelebrationOverlay
import au.com.sharpblue.futz.core.LocalReduceMotion
import au.com.sharpblue.futz.core.LocalResting
import au.com.sharpblue.futz.core.OnChange
import au.com.sharpblue.futz.core.go
import au.com.sharpblue.futz.games.anagram.AnagramGameScreen
import au.com.sharpblue.futz.games.anagram.AnagramHomeScreen
import au.com.sharpblue.futz.games.arrows.ArrowsGameScreen
import au.com.sharpblue.futz.games.arrows.ArrowsHomeScreen
import au.com.sharpblue.futz.games.blocks.BlocksGameScreen
import au.com.sharpblue.futz.games.blocks.BlocksHomeScreen
import au.com.sharpblue.futz.games.bus.BusGameScreen
import au.com.sharpblue.futz.games.bus.BusHomeScreen
import au.com.sharpblue.futz.games.hexes.HexesGameScreen
import au.com.sharpblue.futz.games.hexes.HexesHomeScreen
import au.com.sharpblue.futz.games.lab.LabGameScreen
import au.com.sharpblue.futz.games.lab.LabHomeScreen
import au.com.sharpblue.futz.games.sudoku.EnterPuzzleScreen
import au.com.sharpblue.futz.games.sudoku.RuleScreen
import au.com.sharpblue.futz.games.sudoku.SudokuGameScreen
import au.com.sharpblue.futz.games.sudoku.SudokuHomeScreen
import au.com.sharpblue.futz.history.HistoryScreen
import au.com.sharpblue.futz.history.LocalNavigator
import au.com.sharpblue.futz.home.DebugLaunch
import au.com.sharpblue.futz.home.HomeScreen
import au.com.sharpblue.futz.home.NavigationStack
import au.com.sharpblue.futz.home.Route
import au.com.sharpblue.futz.home.Workshop
import au.com.sharpblue.futz.match.MatchGameScreen
import au.com.sharpblue.futz.match.MatchLobbyScreen

class MainActivity : ComponentActivity() {
    /** Animations are turned off in the phone's settings. */
    private var still by mutableStateOf(false)

    /** The battery saver's on, or the phone's hot. */
    private var resting by mutableStateOf(false)
    private val power by lazy { getSystemService(PowerManager::class.java) }
    private val saverChanged = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = checkPower()
    }
    private val heatChanged by lazy { PowerManager.OnThermalStatusChangedListener { checkPower() } }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        turn(resources.configuration)
        val stores = (application as FutzApp).stores
        if (savedInstanceState == null) DebugLaunch.begin(intent, stores)
        setContent {
            CompositionLocalProvider(LocalReduceMotion provides still, LocalResting provides resting, LocalNavigator provides stores.navigator) {
                MaterialTheme(darkColorScheme(primary = Workshop.flame)) { Futz(stores) }
            }
        }
    }

    override fun onStart() {
        super.onStart()
        registerReceiver(saverChanged, IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED))
        power.addThermalStatusListener(mainExecutor, heatChanged)
        checkPower()
    }

    override fun onStop() {
        super.onStop()
        unregisterReceiver(saverChanged)
        power.removeThermalStatusListener(heatChanged)
    }

    private fun checkPower() {
        resting = power.isPowerSaveMode || power.currentThermalStatus >= PowerManager.THERMAL_STATUS_SEVERE
    }

    override fun onResume() {
        super.onResume()
        still = Settings.Global.getFloat(contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        turn(newConfig)
    }

    /** Upright on a phone; any way up on a tablet (or a phone that unfolds into one). */
    private fun turn(configuration: Configuration) {
        requestedOrientation = if (configuration.smallestScreenWidthDp < 600) ActivityInfo.SCREEN_ORIENTATION_PORTRAIT else ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
    }

    @Composable
    private fun Futz(stores: Stores) {
        val navigator = stores.navigator
        val match = stores.match
        LaunchedEffect(Unit) { stores.loading.await() }
        // Out of head to head: stop looking for phones, and drop the match.
        OnChange(Route.Match in navigator.path) { _, inMatch -> if (!inMatch) match.leave() }
        // A phone that locks itself while its player thinks drops out.
        LaunchedEffect(match.connected) {
            if (match.connected) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
        // In a match, the way out's in the match's bar.
        NavigationStack(navigator, { if (navigator.path.lastOrNull() != Route.MatchGame) navigator.back() }) { route -> Screen(route, stores) }
        // Left before the end was shown: celebrate wherever you've gone.
        OnChange(navigator.path) { _, _ -> Celebration.leftGame() }
        CelebrationOverlay()
        stores.error?.let { Alert("Something went wrong", it, stores::clearErrors) }
    }

    @Composable
    private fun Screen(route: Route?, stores: Stores) {
        val navigator = stores.navigator
        val back = navigator::back
        when (route) {
            null -> HomeScreen(stores, navigator)
            Route.Sudoku -> SudokuHomeScreen(stores.sudoku, navigator)
            Route.SudokuGame -> SudokuGameScreen(stores.sudoku, back) { rule -> go { stores.sudoku.start(rule) } }
            Route.SudokuEnter -> EnterPuzzleScreen(stores.sudoku, navigator)
            is Route.SudokuRule -> RuleScreen(route.rule, stores.sudoku.service, back)
            Route.Anagram -> AnagramHomeScreen(stores.anagram, navigator)
            Route.AnagramGame -> AnagramGameScreen(stores.anagram, back)
            Route.Lab -> LabHomeScreen(stores.lab, navigator)
            Route.LabGame -> LabGameScreen(stores.lab, back)
            Route.Blocks -> BlocksHomeScreen(stores.blocks, navigator)
            Route.BlocksGame -> BlocksGameScreen(stores.blocks, back)
            Route.Hexes -> HexesHomeScreen(stores.hexes, navigator)
            Route.HexesGame -> HexesGameScreen(stores.hexes, back)
            Route.Bus -> BusHomeScreen(stores.bus, navigator)
            Route.BusGame -> BusGameScreen(stores.bus, back)
            Route.Arrows -> ArrowsHomeScreen(stores.arrows, navigator)
            Route.ArrowsGame -> ArrowsGameScreen(stores.arrows, back)
            is Route.History -> HistoryScreen(route.game, stores.history, back)
            Route.Match -> MatchLobbyScreen(stores.match, navigator)
            Route.MatchGame -> MatchGameScreen(stores.match, navigator)
        }
    }
}
