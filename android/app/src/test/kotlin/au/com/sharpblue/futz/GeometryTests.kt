package au.com.sharpblue.futz

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import au.com.sharpblue.futz.core.Room
import au.com.sharpblue.futz.games.anagram.AnagramLayout
import au.com.sharpblue.futz.games.anagram.GridLimits
import au.com.sharpblue.futz.games.arrows.*
import au.com.sharpblue.futz.games.bus.*
import au.com.sharpblue.futz.games.hexes.*
import au.com.sharpblue.futz.games.sudoku.GridFinder
import au.com.sharpblue.futz.games.sudoku.PuzzleScanner
import org.junit.Assert.*
import org.junit.Test
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin

class RoomTest {
    @Test fun `only a wide screen puts things side by side`() {
        assertFalse("phone", Room(393f, 750f).wide)
        assertFalse("tablet upright", Room(834f, 1100f).wide)
        assertTrue("tablet on its side", Room(1210f, 740f).wide)
        assertFalse("tablet sharing its screen", Room(400f, 740f).wide)
        assertFalse(Room(393f, 750f).roomy)
        assertTrue(Room(834f, 1100f).roomy)
    }

    @Test fun `a crossword fits a tablet either way up`() {
        val upright = AnagramLayout.gridLimits(Room(744f, 1030f))
        assertEquals(upright, AnagramLayout.gridLimits(Room(1030f, 744f)))
        assertTrue("$upright", upright.cols >= 14 && upright.rows >= 10)
    }

    @Test fun `a phone's crosswords are the size they are on iOS`() = assertEquals(GridLimits(14, 14), AnagramLayout.gridLimits(Room(393f, 759f)))
}

class CubeGeometryTest {
    private fun view(turn: Turn, squares: Int = 8) = CubeView(turn, Size(390f, 500f), squares)
    private val arrows = FakeArrowsService.ARROWS
    private fun near(a: Offset, b: Offset, within: Float = 0.01f) = assertTrue("$a is $b", (a - b).getDistance() < within)

    @Test fun `facing a face turns it to you the right way up`() {
        for (face in CubeFace.all.indices) {
            val v = view(CubeFace.all[face].facing)
            assertEquals(face, CubeFace.all.indices.maxBy { v.facing(it) })
            val middle = v.project(Offset(4f, 4f), face)
            assertTrue(v.project(Offset(5f, 4f), face).x > middle.x)
            assertTrue(v.project(Offset(4f, 5f), face).y > middle.y)
        }
    }

    @Test fun `wherever the cube's turned, a tap lands on the square drawn there`() {
        for (i in 0 until 40) {
            val v = view(Turn.by(i * 0.7, Vec3(sin(i.toDouble()), cos(i * 2.0), 0.5)))
            for (face in CubeFace.all.indices) if (v.facing(face) > 0.05) for (p in listOf(Offset(0.5f, 0.5f), Offset(7.5f, 2.5f), Offset(3.5f, 6.5f))) {
                val (on, at) = v.place(v.project(p, face))!!
                assertEquals(face, on)
                near(at, p)
            }
        }
        assertNull(view(CubeFace.all[0].facing).place(Offset.Zero))
    }

    @Test fun `a tap finds the nearest arrow`() {
        val v = view(CubeFace.all[0].facing)
        assertEquals(0, v.arrow(v.project(Offset(0.5f, 1.5f), 0), arrows))
        assertEquals("just beside it", 1, v.arrow(v.project(Offset(4.2f, 2.5f), 0), arrows))
        assertNull(v.arrow(v.project(Offset(7f, 7f), 0), arrows))
    }

    @Test fun `dragging follows the finger`() {
        val start = Turn.by(0.0, Vec3(0.0, 1.0, 0.0))
        val front = Vec3(0.0, 0.0, 1.0)
        assertTrue(CubeMotion.dragged(start, Offset(0.3f, 0f)).act(front).x > 0.2)
        assertTrue(CubeMotion.dragged(start, Offset(0f, 0.3f)).act(front).y < -0.2)
    }

    @Test fun `where an arrow goes over an edge, both faces draw it to the same place`() {
        val v = view(CubeFace.all[0].facing, 4)
        fun body(face: Int) = ArrowShape.parts(arrows[1], 0f, face).body.flatten()
        assertTrue("past the front's right edge", body(0).maxOf { it.x } > 4)
        assertTrue("and in from the right face's left", body(1).minOf { it.x } < 0)
        near(v.project(Offset(4f, 2.5f), 0), v.project(Offset(0f, 2.5f), 1))
        assertTrue(ArrowShape.parts(arrows[1], 0f, 2).run { body.isEmpty() && tip == null })
        assertEquals("tapped on its tail, round the corner", 1, v.arrow(v.project(Offset(0.5f, 2.5f), 1), arrows))
    }

    @Test fun `a miss comes back to where it was`() {
        assertEquals(0f, ArrowShape.bump(0f), 0f)
        assertEquals(1f, ArrowShape.bump(ArrowShape.CONTACT), 1e-4f)
        assertEquals(0f, ArrowShape.bump(1f), 1e-4f)
        val (moved, dealt) = ArrowShape.parts(arrows[0], 2f, 0) to ArrowShape.parts(arrows[0], 0f, 0)
        assertEquals(2f, moved.body.flatten().minOf { it.x } - dealt.body.flatten().minOf { it.x }, 1e-4f)
        assertEquals(2f, moved.tip!![0].x - dealt.tip!![0].x, 1e-4f)
    }
}

class HexLayoutTest {
    private val cells = (-2..2).flatMap { r -> (-2..2).filter { q -> q + r in -2..2 }.map { listOf(it, r) } }
    private val layout = HexLayout(cells, 2, 374f, 500f)
    private val centre = cells.indexOf(listOf(0, 0))
    private val views = (0..24).flatMap { yaw -> listOf(0f, 0.3f, 0.6f).map { HexSpin(yaw * 0.27f).dragged(Offset(0f, it - 0.3f)) } }

    @Test fun `the board stays on the screen however it is turned`() {
        for (spin in views) for (i in cells.indices) {
            val at = layout.seen(spin).let { it.outline.corners.map { c -> it.center(i) + c * it.hex } }
            for (corner in at) assertTrue("$spin $corner", corner.x in -4f..378f && corner.y in 0f..500f)
        }
    }

    @Test fun `a bare cell is under its middle, whichever way it is turned`() {
        for (spin in views) for (i in cells.indices) {
            val view = layout.seen(spin)
            assertEquals("$spin", i, view.cell(view.center(i), cells.map { 0 }))
        }
        assertNull(layout.cell(Offset(2f, 2f), cells.map { 0 }))
    }

    @Test fun `a tap finds the stack in front`() {
        for (spin in views) {
            val view = layout.seen(spin)
            val heights = cells.map { 6 }
            val front = view.order.last()
            for (up in 0 until 6) assertEquals(front, view.cell(view.spot(front, up), heights))
        }
        // Low down, a tall stack hides the cell behind it; from above, it doesn't.
        val behind = cells.indexOf(listOf(1, -2))
        val heights = cells.indices.map { if (it == centre) 12 else 0 }
        val low = layout.seen(HexSpin(tilt = HexSpin.LOWEST))
        assertEquals(centre, low.cell(low.center(behind), heights))
        val above = layout.seen(HexSpin(tilt = PI.toFloat() / 2))
        assertEquals(behind, above.cell(above.center(behind), heights))
    }

    @Test fun `half a turn puts the back at the front`() {
        val order = layout.order
        assertEquals(-2, cells[order.first()][1])
        assertEquals(2, cells[layout.seen(HexSpin(PI.toFloat())).order.first()][1])
    }

    @Test fun `it tilts no further than side on or straight above`() {
        assertEquals(PI.toFloat() / 2, HexSpin().dragged(Offset(0f, 9f)).tilt, 1e-5f)
        assertEquals(HexSpin.LOWEST, HexSpin().dragged(Offset(0f, -9f)).tilt, 1e-5f)
    }

    @Test fun `it goes back the short way`() {
        val spun = HexSpin(yaw = 4 * PI.toFloat() + 0.5f, tilt = 1.4f)
        assertEquals(0.5f, spun.nearest.yaw, 1e-4f)
        assertFalse(spun.isHome)
        assertTrue(spun.nearest.home(1f).isHome)
    }

    @Test fun `two or three sides of a tile show`() {
        assertEquals(2, HexOutline.home.front.size)
        for (spin in views) assertTrue(HexOutline(spin).front.size in 2..3)
    }
}

class BusDrivingTest {
    private val road = BusRoad(34f, 90f, 393f)
    private fun drive(kind: BusDrive.Kind, route: BusRoute, from: BusPose) = BusDrive(kind, route, from, 1f, 0.0, 1.0)

    /** Every lane to every bay: a bus gets there level, facing the way it went, and is always going forwards and turning smoothly on the way. */
    @Test fun `every way into a bay`() {
        for (lanes in 3..5) for (lane in 0 until lanes) for (stop in 0 until 3) {
            val from = BusPose(Offset(393f / lanes * (lane + 0.5f), 210f), UP, 0.6f)
            val x = 131 * (stop + 0.5f)
            val trip = drive(BusDrive.Kind.ToStop, road.toBay(from, x), from)
            val poses = (0..120).map { trip.pose(it / 120.0) }
            val name = "lane $lane of $lanes to stop $stop"
            assertEquals(name, from.center.x, poses[0].center.x, 0.01f)
            assertEquals(name, from.heading, poses[0].heading, 0.01f)
            assertEquals(name, x, poses[120].center.x, 0.5f)
            assertEquals(name, 34f, poses[120].center.y, 0.5f)
            assertEquals(name, 0f, abs(sin(poses[120].heading)), 0.02f)
            for ((a, b) in poses.zipWithNext()) {
                val ahead = (b.center.x - a.center.x) * cos(a.heading) + (b.center.y - a.center.y) * sin(a.heading)
                assertTrue("$name: backwards", ahead > -0.05f)
                assertTrue("$name: jerked round", abs(atan2(sin(b.heading - a.heading), cos(b.heading - a.heading))) < 0.25f)
            }
        }
    }

    @Test fun `a bus leaves the way it's facing`() {
        for (heading in listOf(0f, PI.toFloat())) {
            val from = BusPose(Offset(196f, 34f), heading, 1f)
            val end = drive(BusDrive.Kind.Leaving, road.away(from), from).last
            assertTrue("out of sight", if (heading == 0f) end.center.x > 393 + 58 else end.center.x < -58)
        }
    }

    @Test fun `it speeds up, then brakes`() {
        val trip = drive(BusDrive.Kind.ToStop, BusRoute(Offset.Zero, 0f).apply { line(Offset(100f, 0f)) }, BusPose(Offset.Zero, 0f, 1f))
        assertEquals(0.0, trip.travelled(0.0), 0.0)
        assertEquals(1.0, trip.travelled(1.0), 0.0001)
        assertTrue(trip.travelled(0.1) < 0.05)
        assertTrue(trip.travelled(0.9) > 0.95)
        assertFalse(trip.braking(0.3))
        assertTrue(trip.braking(0.8))
    }
}

class BusWalkingTest {
    @Test fun `moving up a place starts and ends at rest`() {
        val walk = QueueWalk(3.0, 2.0, 0.0)
        assertEquals(3.0, walk.place(0.0), 0.0001)
        assertEquals(0.0, walk.speed(0.0), 0.0001)
        assertEquals(2.0, walk.place(walk.duration), 0.01)
        assertEquals(0.0, walk.speed(walk.duration), 0.05)
    }

    /**
     * The queue moving up every 150 ms, as when people are boarding: they keep
     * walking forwards, without a jump or a stop, and never go too far.
     */
    @Test fun `a queue on the move keeps walking`() {
        var walk = QueueWalk(10.0, 9.0, 0.0)
        var last = 10.0
        for (move in 0 until 8) {
            for (frame in 0 until 15) {
                val now = move * 0.15 + frame * 0.01
                val place = walk.place(now)
                assertTrue("backwards", place <= last + 0.0001)
                assertTrue("jumped", last - place < 0.12)
                assertTrue("overshot", place >= walk.to - 0.0001)
                if (move > 0) assertTrue("stopped", walk.speed(now) < -1)
                last = place
            }
            val now = (move + 1) * 0.15
            walk = QueueWalk(walk.place(now), walk.to - 1, now, walk.speed(now))
        }
    }

    @Test fun `boarding goes from the queue to the bus`() {
        val walk = BoardingWalk(0.0, 0.0)
        val (o, end) = Offset(170f, 150f) to Offset(330f, 220f)
        assertEquals(o, BoardingWalk.point(walk.progress(0.0), o, end))
        val there = BoardingWalk.point(walk.progress(WalkTiming.BOARD), o, end)
        assertEquals(end.x, there.x, 0.01f)
        assertEquals(end.y, there.y, 0.01f)
        val progress = (0..50).map { walk.progress(WalkTiming.BOARD * it / 50) }
        for ((a, b) in progress.zipWithNext()) assertTrue(b > a)
    }
}

class PuzzleScannerTest {
    private fun glyph(c: Char, row: Int, col: Int, dx: Float = 0.5f, height: Float = 0.06f) = PuzzleScanner.Glyph(c, (col + dx) / 9, (row + 0.5f) / 9, height)

    @Test fun `digits land in the cell their centre is in`() {
        val values = PuzzleScanner.place(listOf(glyph('5', 0, 0), glyph('3', 4, 7), glyph('9', 8, 8)))
        assertEquals(mapOf(0 to 5, 4 * 9 + 7 to 3, 80 to 9), values.withIndex().filter { it.value != 0 }.associate { it.index to it.value })
    }

    @Test fun `zeroes, letters and huge characters are skipped`() =
        assertEquals(List(81) { 0 }, PuzzleScanner.place(listOf(glyph('0', 0, 0), glyph('x', 1, 1), glyph('7', 2, 2, height = 0.3f))))

    @Test fun `lookalike letters count unless they could be a grid line`() {
        val values = PuzzleScanner.place(listOf(glyph('S', 0, 0), glyph('l', 0, 1), glyph('I', 0, 2, dx = 0.02f)))
        assertEquals(listOf(5, 1, 0), values.take(3))
    }

    @Test fun `the first digit in a cell wins`() = assertEquals(4, PuzzleScanner.place(listOf(glyph('4', 3, 3), glyph('8', 3, 3, dx = 0.6f)))[30])

    @Test fun `digits read upside down are turned over`() = assertEquals("1986", "1689".map(PuzzleScanner::turnedOver).joinToString(""))

    /** A grid on a page, at an angle, with a heading over it and a shadow across it. */
    @Test fun `the grid is found on a page`() {
        val (w, h) = 480 to 600
        for (angle in listOf(-0.08, 0.0, 0.05)) {
            val middle = Offset(w / 2f, h / 2f + 30)
            val half = 170f
            val turn = { p: Offset -> Offset((middle.x + p.x * cos(angle) - p.y * sin(angle)).toFloat(), (middle.y + p.x * sin(angle) + p.y * cos(angle)).toFloat()) }
            val grey = IntArray(w * h) {
                val (x, y) = it % w - middle.x to it / w - middle.y
                val gx = x * cos(angle) + y * sin(angle) + half
                val gy = -x * sin(angle) + y * cos(angle) + half
                val unit = half * 2 / 9
                fun onLine(v: Double) = abs(v / unit - Math.round(v / unit)) * unit < 1.2
                val inside = gx > -1.2 && gy > -1.2 && gx < half * 2 + 1.2 && gy < half * 2 + 1.2
                val heading = it / w in 40..60 && it % w in 100..300 && (it % w) / 8 % 2 == 0
                (if (inside && (onLine(gx) || onLine(gy)) || heading) 40 else 235) - (it % w) * 70 / w
            }
            val found = GridFinder(grey, w, h).corners()
            assertNotNull("at $angle", found)
            listOf(Offset(-half, -half), Offset(half, -half), Offset(half, half), Offset(-half, half)).forEachIndexed { i, corner ->
                val at = Offset(found!![i * 2], found[i * 2 + 1])
                assertTrue("at $angle, corner $i is at $at, not ${turn(corner)}", (at - turn(corner)).getDistance() < 4)
            }
        }
        assertNull("a blank page has none", GridFinder(IntArray(w * h) { 230 }, w, h).corners())
    }
}
