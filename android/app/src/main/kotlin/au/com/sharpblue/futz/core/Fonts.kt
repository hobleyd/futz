package au.com.sharpblue.futz.core

import androidx.compose.ui.text.ExperimentalTextApi
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import au.com.sharpblue.futz.R

/**
 * The iOS app is set in fonts that come with iOS, which Apple doesn't license
 * for anywhere else. These are the nearest with open licences (in
 * android/font-licences).
 */
@OptIn(ExperimentalTextApi::class)
object Fonts {
    private fun variable(id: Int, weight: FontWeight, style: FontStyle = FontStyle.Normal) =
        Font(id, weight, style, variationSettings = FontVariation.Settings(FontVariation.weight(weight.weight)))

    /** For Didot. */
    val didone = FontFamily(
        variable(R.font.playfair, FontWeight.Normal), variable(R.font.playfair, FontWeight.Bold),
        variable(R.font.playfair_italic, FontWeight.Normal, FontStyle.Italic),
    )
    /** For Chalkboard. */
    val blackboard = FontFamily(
        Font(R.font.comic_neue_light, FontWeight.Light), Font(R.font.comic_neue_regular, FontWeight.Normal), Font(R.font.comic_neue_bold, FontWeight.Bold),
    )
    /** For Noteworthy. */
    val pen = FontFamily(Font(R.font.kalam_light, FontWeight.Light), Font(R.font.kalam_bold, FontWeight.Bold))
    /** For Chalkduster. */
    val chalk = FontFamily(Font(R.font.cabin_sketch_bold, FontWeight.Bold))
    /** For Baskerville. */
    val baskerville = FontFamily(
        variable(R.font.baskervville, FontWeight.Normal), variable(R.font.baskervville, FontWeight.SemiBold),
        variable(R.font.baskervville_italic, FontWeight.Normal, FontStyle.Italic), variable(R.font.baskervville_italic, FontWeight.SemiBold, FontStyle.Italic),
    )
    /** For American Typewriter. */
    val typewriter = FontFamily(Font(R.font.special_elite))
    /** For Gill Sans. */
    val signs = FontFamily(variable(R.font.cabin, FontWeight.Normal), variable(R.font.cabin, FontWeight.Bold))
    /** For SF Rounded. */
    val rounded = FontFamily(variable(R.font.nunito, FontWeight.Bold), variable(R.font.nunito, FontWeight.ExtraBold))
}
