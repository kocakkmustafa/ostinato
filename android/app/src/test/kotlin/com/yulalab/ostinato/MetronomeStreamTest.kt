package com.yulalab.ostinato

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** O2-143: the click of a line in 6/8. Dart reference: `metronome.dart`. */
class MetronomeStreamTest {
  private fun spec(lead: IntArray = IntArray(0), loop: IntArray = intArrayOf(2)) =
    MetronomeStreamSpec(48000, 9600, 3, floatArrayOf(1f), floatArrayOf(.5f), 150, lead, loop)

  /** Half beat → level of every click in [bars] bars. */
  private fun clicks(spec: MetronomeStreamSpec, bars: Int): Map<Int, Float> {
    val out = FloatArray(bars * 3 * 9600)
    MetronomeStreamRenderer(spec).render(0, out)
    return out.indices.filter { out[it] != 0f }.associate {
      assertEquals(0, it % 4800)
      it / 4800 to out[it]
    }
  }

  @Test fun everyQuarterWithoutAPattern() {
    assertEquals(mapOf(0 to 1f, 2 to .5f, 4 to .5f, 6 to 1f, 8 to .5f, 10 to .5f), clicks(spec(), 2))
  }

  @Test fun barsOfThreeFourThenSixEight() {
    val s = spec(intArrayOf(2), intArrayOf(3))
    assertTrue(s.isValid)
    assertEquals(
      mapOf(0 to 1f, 2 to .5f, 4 to .5f, 6 to 1f, 9 to .5f, 12 to 1f, 15 to .5f), clicks(s, 3))
  }

  @Test fun blocksEqualTheWhole() {
    val renderer = MetronomeStreamRenderer(spec(intArrayOf(2, 3), intArrayOf(3, 2)))
    val whole = FloatArray(6 * 28800).also { renderer.render(0, it) }
    val parts = FloatArray(whole.size)
    for (from in whole.indices step 256) {
      val block = FloatArray(minOf(256, whole.size - from))
      renderer.render(from.toLong(), block)
      block.copyInto(parts, from)
    }
    assertArrayEquals(whole, parts, 0f)
  }

  @Test fun patternsThatDoNotFillABarAreRefused() {
    assertFalse(spec(loop = IntArray(0)).isValid)
    assertFalse(spec(loop = intArrayOf(0)).isValid)
    assertFalse(spec(loop = intArrayOf(4)).isValid)
    assertFalse(MetronomeStreamSpec(48000, 9600, 4, floatArrayOf(1f), floatArrayOf(.5f), 150,
      loopClicks = intArrayOf(3)).isValid)
  }
}
