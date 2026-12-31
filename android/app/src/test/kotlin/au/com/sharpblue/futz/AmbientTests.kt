package au.com.sharpblue.futz

import au.com.sharpblue.futz.core.untilNext
import org.junit.Assert.assertEquals
import org.junit.Test

class AmbientTests {
    @Test
    fun everythingAtOneRateIsDrawnAtTheSameMoments() {
        // Ten times a second: whenever it's asked, it's just past the next tenth.
        for (at in listOf(0L, 1L, 30L, 99L, 100L, 250L)) {
            val next = at + untilNext(at * 1_000_000, 10)
            assertEquals("from $at ms", (at / 100 + 1) * 100 + 1, next)
        }
    }
}
