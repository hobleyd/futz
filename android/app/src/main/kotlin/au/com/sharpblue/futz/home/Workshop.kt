package au.com.sharpblue.futz.home

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import au.com.sharpblue.futz.core.Lcg
import au.com.sharpblue.futz.core.LocalReduceMotion
import au.com.sharpblue.futz.core.a
import au.com.sharpblue.futz.core.frameClock
import au.com.sharpblue.futz.core.inDp
import au.com.sharpblue.futz.core.rgb
import kotlin.math.sin

/**
 * The home page's look: idle hands are the devil's workshop. Soot and
 * oxblood, embers drifting up, brass fittings.
 */
object Workshop {
    val soot = rgb(0.06, 0.04, 0.04)
    val char = rgb(0.13, 0.08, 0.07)
    val oxblood = rgb(0.30, 0.05, 0.05)
    val ember = rgb(1.00, 0.42, 0.14)
    val flame = rgb(1.00, 0.72, 0.32)
    val ash = rgb(0.95, 0.90, 0.84)
    val smoke = rgb(0.72, 0.64, 0.58)
    val brass = rgb(0.82, 0.63, 0.33)
}

/** Soot above, the forge's glow below, and embers rising off it. With animations off, the embers hold still. */
@Composable
fun WorkshopBackground() {
    val still = LocalReduceMotion.current
    val time by frameClock(!still)
    Canvas(Modifier.fillMaxSize()) {
        drawRect(Brush.verticalGradient(listOf(Workshop.soot, Workshop.char, Workshop.oxblood)))
        drawRect(Brush.radialGradient(listOf(Workshop.ember.a(0.28f), Color.Transparent), Offset(size.width / 2, size.height), 520 * density))
        val t = if (still) 0.0 else time
        val (width, height) = size.width / density to size.height / density
        inDp {
            // Each rises at its own pace, swaying, fading as it goes. Their
            // paths come from a fixed seed, so they're the same every visit.
            val rng = Lcg(0xF1A3E)
            repeat(34) {
                val x0 = rng.next()
                val phase = rng.next()
                val speed = 0.025 + rng.next() * 0.05
                val sway = 8 + rng.next() * 22
                val r = (0.8 + rng.next() * 1.8).toFloat()
                val rise = (phase + t * speed) % 1
                val at = Offset((width * x0 + sin(t * 0.9 + phase * 12) * sway).toFloat(), (height * (1.05 - rise * 1.1)).toFloat())
                val fade = (if (rise < 0.15) rise / 0.15 else 1 - (rise - 0.15) / 0.85).toFloat()
                drawCircle(Workshop.ember.a(0.10f * fade), r * 3, at)
                drawCircle(Workshop.flame.a(0.75f * fade), r, at)
            }
        }
    }
}
