package au.com.sharpblue.futz.core

import android.view.HapticFeedbackConstants
import android.view.View
import androidx.activity.compose.LocalActivity
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.dropShadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.shadow.Shadow
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat

/** Animations are turned off in the phone's settings. */
val LocalReduceMotion = staticCompositionLocalOf { false }

/** The battery saver's on, or the phone's hot, so backgrounds hold still. */
val LocalResting = staticCompositionLocalOf { false }

/**
 * Playing a match against another phone: the bar to show above the game. A
 * game's screen then leaves out starting another game, giving up and leaving
 * (the bar has those).
 */
val LocalMatchBar = compositionLocalOf<(@Composable () -> Unit)?> { null }
val inMatch: Boolean @Composable get() = LocalMatchBar.current != null

// MARK: Text and icons

/** Text `size` high, in the colour around it unless it's told. */
@Composable
fun Txt(
    text: String, size: Number = 17, modifier: Modifier = Modifier, color: Color = Color.Unspecified,
    family: FontFamily? = null, weight: FontWeight? = null, italic: Boolean = false, align: TextAlign? = null,
    maxLines: Int = Int.MAX_VALUE, tracking: Number = 0, underline: Boolean = false, struck: Boolean = false,
    /** Gets smaller, down to this share of its size, rather than run out of room. */
    shrink: Float? = null,
) {
    val style = TextStyle(
        color = if (color == Color.Unspecified) LocalContentColor.current else color, fontSize = size.toFloat().sp, fontFamily = family,
        fontWeight = weight, fontStyle = if (italic) FontStyle.Italic else null, textAlign = align ?: TextAlign.Unspecified,
        letterSpacing = tracking.toFloat().sp, fontFeatureSettings = "tnum", textDecoration = if (underline) TextDecoration.Underline else if (struck) TextDecoration.LineThrough else null,
    )
    BasicText(text, modifier, style, maxLines = if (shrink != null) 1 else maxLines, overflow = TextOverflow.Ellipsis,
        autoSize = shrink?.let { TextAutoSize.StepBased((size.toFloat() * it).sp, size.toFloat().sp, 0.5.sp) })
}

/** An icon beside words that say the same, so it isn't read out. */
@Composable
fun Ic(icon: ImageVector, size: Number = 20, tint: Color = LocalContentColor.current, modifier: Modifier = Modifier, label: String? = null) =
    Icon(icon, label, modifier.size(size.toFloat().dp), tint)

/** A line of a "how to play" list. */
@Composable
fun Rule(icon: ImageVector, tint: Color, text: String) = Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
    Ic(icon, 20, tint, Modifier.padding(top = 1.dp))
    Txt(text, 15, Modifier.weight(1f))
}

// MARK: Shapes and presses

/** A soft shadow, or in a bright colour, a glow. */
fun Modifier.glow(shape: Shape, color: Color, radius: Dp, y: Dp = 0.dp): Modifier =
    if (color.alpha == 0f || radius <= 0.dp) this else dropShadow(shape, Shadow(radius = radius, color = color, offset = DpOffset(0.dp, y)))

/** A panel: filled and edged, padding inside. */
fun Modifier.panel(fill: Color, edge: Color, radius: Dp, width: Dp = 1.dp, padding: Dp = 14.dp): Modifier {
    val shape = RoundedCornerShape(radius)
    return background(fill, shape).border(width, edge, shape).padding(padding)
}

/** Can be tapped, and sinks (or swells) to `scale` while it's held. */
fun Modifier.press(enabled: Boolean = true, scale: Float = 0.97f, label: String? = null, onClick: () -> Unit): Modifier = composed {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val size by animateFloatAsState(if (pressed) scale else 1f, spring(0.7f, 1200f), label = "press")
    graphicsLayer { scaleX = size; scaleY = size }
        .clickable(source, null, enabled, onClickLabel = label, role = Role.Button, onClick = onClick)
}

/** No wider than reads (or taps) comfortably, in the middle of the screen. A phone's narrower than any of these. */
@Composable
fun Comfortable(width: Dp = 680.dp, modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) =
    Box(modifier.fillMaxWidth(), Alignment.TopCenter) { Box(Modifier.widthIn(max = width).fillMaxWidth(), content = content) }

/**
 * A page that scrolls: on down under the bar along the bottom of the screen,
 * with room at the end to bring the last of it clear.
 */
@Composable
fun ScrollingPage(content: @Composable ColumnScope.() -> Unit) {
    val density = LocalDensity.current
    val under = WindowInsets.navigationBars.getBottom(density)
    Column(Modifier.fillMaxSize().layout { page, constraints ->
        val placed = page.measure(constraints.copy(minHeight = constraints.maxHeight + under, maxHeight = constraints.maxHeight + under))
        layout(placed.width, constraints.maxHeight) { placed.place(0, 0) }
    }.verticalScroll(rememberScrollState())) {
        content()
        Spacer(Modifier.height(with(density) { under.toDp() }))
    }
}

/** A front page: a column that scrolls. */
@Composable
fun FrontPage(spacing: Dp = 12.dp, width: Dp = 680.dp, content: @Composable ColumnScope.() -> Unit) =
    ScrollingPage {
        Comfortable(width) {
            Column(Modifier.fillMaxWidth().padding(16.dp), Arrangement.spacedBy(spacing), Alignment.CenterHorizontally, content)
        }
    }

@Composable
fun FilledButton(text: String, fill: Color, ink: Color, modifier: Modifier = Modifier, icon: ImageVector? = null, enabled: Boolean = true, onClick: () -> Unit) =
    Row(modifier.press(enabled, onClick = onClick).alpha(if (enabled) 1f else 0.5f).background(fill, RoundedCornerShape(12.dp)).padding(horizontal = 16.dp, vertical = 10.dp),
        Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        icon?.let { Ic(it, 18, ink) }
        Txt(text, 16, color = ink, weight = FontWeight.SemiBold, maxLines = 1)
    }

@Composable
fun TintedButton(text: String, tint: Color, modifier: Modifier = Modifier, size: Int = 16, onClick: () -> Unit) =
    Box(modifier.press(onClick = onClick).background(tint.a(0.18f), RoundedCornerShape(12.dp)).padding(horizontal = (size * 0.85f).dp, vertical = (size * 0.55f).dp)) {
        Txt(text, size, color = tint, weight = FontWeight.SemiBold, maxLines = 1)
    }

/** An icon over a word, sharing a row with others: undo, restart, hint. */
@Composable
fun RowScope.ControlTile(title: String, icon: ImageVector, enabled: Boolean, ink: Color, fill: Color, onClick: () -> Unit) {
    val shape = RoundedCornerShape(14.dp)
    val color = if (enabled) ink else ink.a(0.35f)
    Column(Modifier.weight(1f).press(enabled, onClick = onClick).background(fill, shape).border(1.dp, color.a(0.35f), shape).padding(vertical = 9.dp),
        Arrangement.spacedBy(3.dp), Alignment.CenterHorizontally) {
        Ic(icon, 23, color)
        Txt(title, 12, color = color, weight = FontWeight.SemiBold)
    }
}

// MARK: Screens

/** How much space a screen has, whatever it's on: a phone, or a tablet either way up or sharing its screen. In dp. */
data class Room(val width: Float, val height: Float) {
    /** Space to make things bigger than on a phone. */
    val roomy: Boolean get() = minOf(width, height) >= 560
    /** Wider than it's tall, with space for the controls beside the board. */
    val wide: Boolean get() = width >= 760 && width > height * 1.05f
}

@Composable
fun RoomReader(modifier: Modifier = Modifier, content: @Composable BoxScope.(Room) -> Unit) =
    BoxWithConstraints(modifier.fillMaxSize()) { content(Room(maxWidth.value, maxHeight.value)) }

/** Something to do from a screen's menu. */
class MenuItem(val title: String, val icon: ImageVector, val enabled: Boolean = true, val onClick: () -> Unit)

/**
 * A game's screen: its background right to the edges, and a bar along the
 * top with the way back, its title and its menu, then (in a match) the match's bar.
 */
@Composable
fun GameScreen(
    dark: Boolean, ink: Color, tint: Color, background: @Composable () -> Unit, onBack: () -> Unit,
    title: @Composable () -> Unit, menu: List<MenuItem> = emptyList(), action: (@Composable () -> Unit)? = null,
    content: @Composable BoxScope.() -> Unit,
) {
    BarIcons(light = dark)
    val matchBar = LocalMatchBar.current
    MaterialTheme(if (dark) darkColorScheme(primary = tint, onPrimary = Color.Black) else lightColorScheme(primary = tint)) {
        CompositionLocalProvider(LocalContentColor provides ink) {
            Box(Modifier.fillMaxSize()) {
                background()
                Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
                    Box(Modifier.fillMaxWidth().heightIn(min = 52.dp)) {
                        if (matchBar == null) {
                            IconButton(onBack, Modifier.align(Alignment.CenterStart).padding(start = 4.dp)) { Icon(Sym.back, "Back", tint = tint) }
                        }
                        Column(Modifier.align(Alignment.Center).padding(horizontal = 56.dp), horizontalAlignment = Alignment.CenterHorizontally) { title() }
                        Row(Modifier.align(Alignment.CenterEnd).padding(end = 4.dp)) {
                            action?.invoke()
                            if (menu.isNotEmpty()) Overflow(menu, tint)
                        }
                    }
                    matchBar?.invoke()
                    Box(Modifier.weight(1f).fillMaxWidth(), content = content)
                }
            }
        }
    }
}

@Composable
private fun Overflow(items: List<MenuItem>, tint: Color) {
    var open by remember { mutableStateOf(false) }
    Box {
        IconButton({ open = true }) { Icon(Sym.more, "Menu", tint = tint) }
        DropdownMenu(open, { open = false }) {
            for (item in items) DropdownMenuItem({ Text(item.title) }, { open = false; item.onClick() }, leadingIcon = { Icon(item.icon, null) }, enabled = item.enabled)
        }
    }
}

/** The status bar's icons, to be seen against the screen. */
@Composable
fun BarIcons(light: Boolean) {
    val window = LocalActivity.current?.window ?: return
    val view = LocalView.current
    SideEffect {
        WindowCompat.getInsetsController(window, view).run {
            isAppearanceLightStatusBars = !light
            isAppearanceLightNavigationBars = !light
        }
    }
}

/** Nothing to play. */
@Composable
fun BoxScope.Nothing(title: String, icon: ImageVector) = Column(Modifier.align(Alignment.Center).alpha(0.6f), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
    Ic(icon, 44)
    Txt(title, 20, weight = FontWeight.Bold)
}

@Composable
fun BoxScope.BusyOverlay(busy: Boolean) {
    if (!busy) return
    // Over everything, so nothing else can be started meanwhile.
    Box(Modifier.matchParentSize().clickable(remember { MutableInteractionSource() }, null) {}, Alignment.Center) { CircularProgressIndicator() }
}

/** Asks before doing something there's no going back from. */
@Composable
fun Confirm(title: String, confirm: String, message: String? = null, onDismiss: () -> Unit, onConfirm: () -> Unit) = AlertDialog(
    onDismissRequest = onDismiss,
    title = { Text(title) },
    text = message?.let { { Text(it) } },
    confirmButton = { TextButton({ onDismiss(); onConfirm() }) { Text(confirm, color = MaterialTheme.colorScheme.error) } },
    dismissButton = { TextButton(onDismiss) { Text("Cancel", color = MaterialTheme.colorScheme.onSurface) } },
)

/** Says what went wrong. */
@Composable
fun Alert(title: String, message: String, onDismiss: () -> Unit) = AlertDialog(
    onDismissRequest = onDismiss, title = { Text(title) }, text = { Text(message) },
    confirmButton = { TextButton(onDismiss) { Text("OK", color = MaterialTheme.colorScheme.onSurface) } },
)

// MARK: Feel

enum class Buzz { Selection, Light, Medium, Success, Warning, Error }

fun View.buzz(kind: Buzz) {
    val modern = android.os.Build.VERSION.SDK_INT >= 30
    performHapticFeedback(when (kind) {
        Buzz.Selection -> HapticFeedbackConstants.CLOCK_TICK
        Buzz.Light -> HapticFeedbackConstants.KEYBOARD_TAP
        Buzz.Medium -> HapticFeedbackConstants.CONTEXT_CLICK
        Buzz.Success -> if (modern) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.CONTEXT_CLICK
        Buzz.Warning, Buzz.Error -> if (modern) HapticFeedbackConstants.REJECT else HapticFeedbackConstants.LONG_PRESS
    })
}

/** Runs `then` when `value` changes, but not for what it was to begin with. */
@Composable
fun <T> OnChange(value: T, then: suspend (old: T, new: T) -> Unit) {
    val last = remember { arrayOf<Any?>(value) }
    LaunchedEffect(value) {
        @Suppress("UNCHECKED_CAST") val old = last[0] as T
        last[0] = value
        if (old != value) then(old, value)
    }
}

/** A buzz whenever `value` changes, if `whether` says so. */
@Composable
fun <T> Feel(value: T, kind: Buzz, whether: (old: T, new: T) -> Boolean = { _, new -> new != null }) {
    val view = LocalView.current
    OnChange(value) { old, new -> if (whether(old, new)) view.buzz(kind) }
}

/** Text in here keeps its size, whatever the phone's text size: it's sized to fit something. */
@Composable
fun Fixed(content: @Composable () -> Unit) {
    val density = androidx.compose.ui.platform.LocalDensity.current
    CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(density.density, 1f), content = content)
}
