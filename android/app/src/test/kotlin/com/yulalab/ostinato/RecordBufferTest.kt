package com.yulalab.ostinato

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class RecordBufferTest {
  private fun milliseconds(bytes: Int, sampleRate: Int) = bytes / 2 * 1000L / sampleRate

  /** A busy device read more than 182 ms late, and Android threw sound away. */
  @Test fun aReadThatIsOneSecondLateLosesNoSound() {
    for (rate in listOf(16_000, 44_100, 48_000)) {
      assertTrue("$rate", milliseconds(recordBufferBytes(8_720, rate), rate) >= 1_000)
    }
  }

  @Test fun aDeviceThatAsksForMoreGetsMore() {
    assertEquals(400_000, recordBufferBytes(200_000, 48_000))
  }
}
