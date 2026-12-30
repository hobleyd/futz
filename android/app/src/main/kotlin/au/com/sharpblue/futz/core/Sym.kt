package au.com.sharpblue.futz.core

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.*
import androidx.compose.material.icons.filled.*
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.VectorGroup
import androidx.compose.ui.graphics.vector.VectorPath
import androidx.compose.ui.graphics.vector.path
import androidx.compose.ui.graphics.vector.toPath
import androidx.compose.ui.unit.dp

/** Every icon the app uses, by what it's of. */
object Sym {
    private fun drawn(name: String, block: androidx.compose.ui.graphics.vector.PathBuilder.() -> Unit) =
        ImageVector.Builder(name, 24.dp, 24.dp, 24f, 24f).path(fill = SolidColor(Color.Black), pathBuilder = block).build()

    val triangle = drawn("triangle") { moveTo(12f, 3f); lineTo(22f, 21f); lineTo(2f, 21f); close() }
    val sparkle = drawn("sparkle") {
        moveTo(12f, 1f); quadTo(13.2f, 10.8f, 23f, 12f); quadTo(13.2f, 13.2f, 12f, 23f)
        quadTo(10.8f, 13.2f, 1f, 12f); quadTo(10.8f, 10.8f, 12f, 1f); close()
    }
    val pointer = drawn("pointer") {
        moveTo(6f, 2f); lineTo(6f, 19f); lineTo(10.2f, 15.2f); lineTo(13f, 21.8f); lineTo(15.8f, 20.6f); lineTo(13f, 14.2f); lineTo(18.6f, 14.2f); close()
    }

    private val I = Icons.Filled
    private val M = Icons.AutoMirrored.Filled
    val atom = I.Coronavirus; val heart = I.Favorite; val drop = I.WaterDrop; val flame = I.LocalFireDepartment
    val sparkles = I.AutoAwesome; val bolt = I.Bolt; val cross = I.Add; val snowflake = I.AcUnit; val leaf = I.Eco
    val moon = I.DarkMode; val circle = I.Circle; val square = I.Square; val star = I.Star; val sun = I.LightMode
    val root = I.Functions; val books = M.LibraryBooks; val testtube = I.Science; val blocks = I.GridView; val hexagon = I.Hexagon
    val bus = I.DirectionsBus; val cube = I.ViewInAr; val people = I.People; val person = I.Person; val hourglass = I.HourglassBottom
    val chevronRight = I.ChevronRight; val chevronUp = I.KeyboardArrowUp; val chevronDown = I.KeyboardArrowDown; val unfold = I.UnfoldMore
    val back = M.ArrowBack; val more = I.MoreVert; val book = M.MenuBook; val bookmark = I.Bookmark
    val grid = I.GridOn; val flag = I.Flag; val undo = M.Undo; val restart = I.RestartAlt; val eraser = M.Backspace
    val pencil = I.Edit; val bulb = I.Lightbulb; val close = I.Close; val scope = I.MyLocation; val number = I.Tag
    val warning = I.Warning; val question = M.Help; val play = I.PlayCircle; val compose = I.EditNote; val info = I.Info
    val paste = I.ContentPaste; val trash = I.Delete; val scan = I.DocumentScanner; val shuffle = I.Shuffle; val hand = I.PanTool
    val bin = I.DeleteForever; val puzzle = I.Extension; val across = I.SwapHoriz; val times = I.Close; val boxed = I.DisabledByDefault
    val tap = I.TouchApp; val gather = I.CloseFullscreen; val wand = I.AutoFixHigh; val stop = I.Report; val chequered = I.SportsScore
    val check = I.Check; val turn = M.CallMissedOutgoing; val rotate = I._3dRotation; val trophy = I.EmojiEvents; val equal = I.DragHandle
    val phone = I.Smartphone; val account = I.AccountCircle; val alert = I.Error; val arrowDown = I.ArrowDropDown; val chart = I.Timeline

    private val paths = HashMap<ImageVector, Path>()

    /** An icon's outline, in a 24 × 24 square, to draw on a canvas at any size. */
    fun outline(icon: ImageVector): Path = paths.getOrPut(icon) {
        Path().also { out ->
            fun add(group: VectorGroup) {
                for (node in group) when (node) {
                    is VectorGroup -> add(node)
                    is VectorPath -> {
                        out.fillType = node.pathFillType
                        out.addPath(node.pathData.toPath())
                    }
                }
            }
            out.fillType = PathFillType.NonZero
            add(icon.root)
        }
    }
}

/** Draws an icon `size` across, in the middle of `center`. */
fun DrawScope.icon(icon: ImageVector, center: Offset, size: Float, color: Color) = withTransform({
    translate(center.x - size / 2, center.y - size / 2)
    scale(size / 24, size / 24, Offset.Zero)
}) { drawPath(Sym.outline(icon), color) }
