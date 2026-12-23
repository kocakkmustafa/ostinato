package com.yulalab.ostinato

import org.junit.Assert.*
import org.junit.Test
import kotlin.math.abs

/** The place of a buffer on the capture clock must not follow the moment its read returned. */
class CaptureClockTest {
  private val rate = 48000
  private val block = 4096
  private fun us(samples: Long) = samples * 1_000_000 / rate

  /** Starts of the buffers that may be used; [late] is how late each read returned, µs. */
  private fun starts(late: List<Long>, settleMs: Int = 0, count: Int = block): List<Pair<Int, Long>> {
    val clock = CaptureClock(rate, settleMs)
    return late.mapIndexedNotNull { i, l ->
      val returned = 1_000_000 + us((i + 1L) * count) + l
      clock.emptyAt(count, returned)
      clock.startUs(count, returned - us(count.toLong()), returned)?.let { i to it }
    }
  }

  /** The same without any loss: sound waits while a read is late, and the next read finds the
   * buffer empty only when less than one block was waiting. */
  private fun startsWithoutLoss(late: List<Long>, settleMs: Int = 0): List<Pair<Int, Long>> {
    val clock = CaptureClock(rate, settleMs)
    return late.mapIndexedNotNull { i, l ->
      val before = if (i == 0) 0L else late[i - 1]
      val waiting = (before * rate / 1_000_000).toInt()
      if (waiting < block) clock.emptyAt(waiting, 1_000_000 + us(i.toLong() * block) + before)
      // A whole block waits: the read returns as soon as it is called.
      val returned = 1_000_000 + us((i + 1L) * block) + l
      val called = if (waiting < block) 1_000_000 + us(i.toLong() * block) + before else returned
      clock.startUs(block, called, returned)?.let { i to it }
    }
  }

  @Test fun aReaderThatStaysBehindMakesNoHole() {
    for (behind in listOf(BEHIND_A, BEHIND_B)) {
      val late = List(20) { (it % 4) * 3_000L } + behind.map { it * 1_000L } + List(30) { 0L }
      val steps = steps(startsWithoutLoss(late))
      assertEquals(late.size - 1, steps.size)
      assertTrue("$steps", steps.all { abs(it) <= 2_000 })
    }
  }

  /** Reads as they were measured: how late each one returned, and how many samples waited after it.
   * [lostUs] of sound is lost in front of read [lostAt]. */
  private fun measuredSteps(reads: List<Pair<Int, Int>>, lostAt: Int = 0, lostUs: Long = 0): List<Long> {
    val clock = CaptureClock(rate, 0)
    var called = 1_000_000L
    return steps(reads.mapIndexed { i, (late, waiting) ->
      val returned = 1_000_000 + us((i + 1L) * block) + late + if (i >= lostAt) lostUs else 0L
      val start = clock.startUs(block, called, returned)!!
      // The next read starts at once; it finds the buffer empty when less than one block waits.
      called = returned
      if (waiting < block) clock.emptyAt(maxOf(0, waiting), returned)
      i to start
    })
  }

  @Test fun theTwoMeasuredPracticesThatEndedByThemselvesHaveNoHole() {
    for (reads in listOf(START_4, START_5)) {
      val steps = measuredSteps(reads)
      assertEquals(31, steps.size)
      assertTrue("$steps", steps.all { abs(it) <= 2_000 })
    }
  }

  /** The same two runs, and sound is really lost before, in and after the late reads. Right after
   * them the loss can show in two steps, because very late reads are still in the window. */
  @Test fun aRealLossBesideLateReadsIsStillFound() {
    val calm = List(30) { (it % 4) * 3_000 to 500 }
    for (reads in listOf(START_4, START_5)) for (lostAt in listOf(14, 22, 26, 31, 34)) {
      val steps = measuredSteps(reads + calm, lostAt, 85_000)
      val holes = steps.withIndex().filter { abs(it.value) > 20_000 }
      assertTrue("$lostAt $holes", holes.size in 1..2)
      // At the end the recording lies as much later as sound was lost.
      val moved = steps.sum() - measuredSteps(reads + calm).sum()
      assertEquals("$lostAt $holes", 85_000.0, moved.toDouble(), 2_000.0)
      assertTrue("$lostAt $holes", holes.all { it.index in lostAt - 1..lostAt + 26 })
    }
  }

  /** One block in 300 ms: the buffer runs over and is never found empty. */
  @Test fun aReaderTooFarBehindHasLostSound() {
    val late = List(70) { maxOf(0, it - 14) * 215_000L }
    val steps = steps(startsWithoutLoss(late))
    assertTrue("$steps", steps.take(18).all { abs(it) <= 2_000 })
    // Seen as soon as more is unread than the buffer holds, and only what is certainly lost.
    assertTrue("$steps", steps.take(20).any { it > 20_000 })
    assertEquals((late.last() + us(block.toLong()) - 1_000_000).toDouble(), steps.sum().toDouble(), 20_000.0)
  }

  /** A stall of 1.1 s loses 100 ms; then the reader keeps pace, always 300 ms behind. The buffer is
   * never found empty again, and the loss must still show at once. */
  @Test fun aLossShowsAlthoughTheReaderStaysBehind() {
    val clock = CaptureClock(rate, 0)
    val late = List(20) { 0L } + List(9) { 1_100_000L - us((it + 1L) * block) } + List(200) { 400_000L }
    val steps = steps(late.mapIndexed { i, l ->
      if (i < 20) clock.emptyAt(block, 1_000_000 + us((i + 1L) * block))
      val returned = 1_000_000 + us((i + 1L) * block) + l
      i to clock.startUs(block, if (i < 20) returned - us(block.toLong()) else returned, returned)!!
    })
    val holes = steps.withIndex().filter { abs(it.value) > 20_000 }
    assertEquals("$holes", 1, holes.size)
    assertEquals("$holes", 19, holes.single().index)
    assertEquals(100_000.0, steps.sum().toDouble(), 2_000.0)
  }

  /** Put aside after its samples were copied, before the clock was read: they have left the buffer,
   * so it has more room than the lateness says. [waiting] and [aside] in ms; nothing is lost. */
  @Test fun aReaderPutAsideAfterItsCopyLostNothing() {
    val blockUs = us(block.toLong())
    for ((waiting, aside) in listOf(0 to 900, 0 to 940, 0 to 980, 400 to 580, 700 to 300, 900 to 80)) {
      val clock = CaptureClock(rate, 0)
      var now = 1_000_000L
      val starts = List(80) { i ->
        val end = 1_000_000 + (i + 1L) * blockUs
        if (i == 30) now += waiting * 1_000L
        val called = now
        if (now < end) { clock.emptyAt(((now - 1_000_000) * rate / 1_000_000 - i.toLong() * block).toInt(), now); now = end }
        if (i == 30) now += aside * 1_000L
        i to clock.startUs(block, called, now)!!
      }
      val steps = steps(starts)
      assertTrue("$waiting $aside $steps", steps.all { abs(it) <= 2_000 })
    }
  }

  /** The reader is behind; twice it was put aside just after it had found the buffer empty, and
   * asked again at the same place. Two such moments are not enough, however often it asked. */
  @Test fun twoEmptyMomentsSeenLateAreNoLoss() {
    val clock = CaptureClock(rate, 0)
    val steps = steps(List(60) { i ->
      val behind = i in 20..36
      val end = 1_000_000 + us((i + 1L) * block)
      if (!behind) clock.emptyAt(block, end)
      if (i == 26 || i == 28) repeat(2) {
        clock.emptyAt(100, 1_000_000 + us(i.toLong() * block + 100) + 40_000 + it * 1_000)
      }
      val returned = end + if (behind) 150_000 else 0
      i to clock.startUs(block, returned - us(block.toLong()), returned)!!
    })
    assertTrue("$steps", steps.all { abs(it) <= 2_000 })
  }

  /** The recording starts with a reader that is behind and keeps pace: no place is known yet. */
  @Test fun theClockWaitsForTheFirstEmptyMoment() {
    val clock = CaptureClock(rate, CaptureClock.SETTLE_MS)
    val starts = List(40) { i ->
      val end = 1_000_000 + us((i + 1L) * block)
      if (i >= 15) clock.emptyAt(block, end)
      val returned = end + if (i < 15) 200_000 else 0
      clock.startUs(block, returned - us(block.toLong()), returned)
    }
    assertTrue(starts.take(15).all { it == null })
    val off = starts.withIndex().filter { it.value != null }
      .map { (i, start) -> start!! - 1_000_000 - us(i.toLong() * block) }
    assertTrue("${off.size}", off.size >= 18)
    assertTrue("$off", off.all { it in -2_000..2_000 })
  }

  @Test fun theClockDoesNotSettleWhileSoundIsWaiting() {
    val late = List(60) { if (it < 12) 200_000L else 0L }
    val starts = startsWithoutLoss(late, settleMs = CaptureClock.SETTLE_MS)
    assertTrue("${starts.size}", starts.size >= 35)
    val off = starts.map { (i, start) -> start - 1_000_000 - us(i.toLong() * block) }
    assertTrue("$off", off.all { it in -2_000..2_000 })
  }

  /** How far each buffer is from the end of the one before it, µs. */
  private fun steps(starts: List<Pair<Int, Long>>, count: Int = block) =
    starts.zipWithNext { (_, a), (_, b) -> b - a - us(count.toLong()) }

  @Test fun lateReadsMakeNoHole() {
    val late = List(60) { if (it % 7 == 3) 60_000L else (it % 4) * 3_000L }
    val steps = steps(starts(late))
    assertEquals(59, steps.size)
    assertTrue("$steps", steps.all { abs(it) <= 2_000 })
  }

  @Test fun aRecordedRunWithLateReadsMakesNoHole() {
    var now = 0L
    val late = MEASURED.map { now += it; now }
    val starts = starts(late, settleMs = CaptureClock.SETTLE_MS)
    val steps = steps(starts)
    assertTrue("${steps.size}", steps.size >= MEASURED.size - 6)
    assertTrue("$steps", steps.all { abs(it) <= 2_000 })
    // And the place is right: at the least late reads, a little off only at the start.
    val off = starts.map { (i, start) -> start - 1_000_000 - us(i.toLong() * block) - late.min() }
    assertTrue("$off", off.all { it in -2_000..20_000 })
    assertTrue("$off", off.drop(20).all { it in -2_000..12_000 })
  }

  @Test fun lostSoundIsStillOneHole() {
    val late = List(80) { (if (it >= 40) 85_000L else 0L) + if (it % 5 == 2) 30_000L else 0L }
    val holes = steps(starts(late)).withIndex().filter { abs(it.value) > 20_000 }
    assertEquals("$holes", 1, holes.size)
    assertEquals(85_000.0, holes.single().value.toDouble(), 2_000.0)
    // Seen within a second and a half of sound.
    assertTrue("$holes", holes.single().index in 39..(40 + 3 * rate / 2 / block))
  }

  @Test fun aLateFirstReadDoesNotMoveTheRecording() {
    val late = List(30) { if (it == 0) 50_000L else 0L }
    val starts = starts(late, settleMs = CaptureClock.SETTLE_MS)
    val (index, start) = starts.first()
    assertTrue("$index", index in 1..5)
    assertEquals((1_000_000 + us(index.toLong() * block)).toDouble(), start.toDouble(), 2_000.0)
  }

  /** The first read comes 800 ms late; the sound that waited is then read at once. */
  @Test fun soundThatWaitedAtTheStartDoesNotMoveTheRecording() {
    val late = List(60) { maxOf(0L, 800_000L - us(it.toLong() * block)) }
    val starts = starts(late, settleMs = CaptureClock.SETTLE_MS)
    assertTrue("${starts.size}", starts.size >= 40)
    val off = starts.map { (i, start) -> start - 1_000_000 - us(i.toLong() * block) }
    assertTrue("$off", off.all { it in -2_000..2_000 })
  }

  @Test fun aSlowlyDriftingClockIsFollowed() {
    // 200 µs per second between the two clocks, for ten minutes.
    val late = List(7_000) { us(it.toLong() * block) / 5_000 }
    val starts = starts(late)
    assertTrue(steps(starts).all { abs(it) <= 2_000 })
    val (index, start) = starts.last()
    val real = 1_000_000 + us(index.toLong() * block) + late[index]
    assertTrue("${start - real}", abs(start - real) <= 5_000)
  }

  @Test fun aClockDriftingTheOtherWayIsFollowed() {
    val late = List(7_000) { -us(it.toLong() * block) / 5_000 }
    val starts = starts(late)
    assertTrue(steps(starts).all { abs(it) <= 2_000 })
    val (index, start) = starts.last()
    val real = 1_000_000 + us(index.toLong() * block) + late[index]
    assertTrue("${start - real}", abs(start - real) <= 5_000)
  }

  @Test fun soundLostWhileTheClockSettlesDoesNotMoveTheRecording() {
    val late = List(30) { if (it >= 2) 85_000L else 0L }
    val (index, start) = starts(late, settleMs = CaptureClock.SETTLE_MS).last()
    assertEquals((1_085_000 + us(index.toLong() * block)).toDouble(), start.toDouble(), 2_000.0)
  }

  @Test fun shortAndLongReadsInTurnNeverGoBackwards() {
    val clock = CaptureClock(rate, 0)
    var read = 0L; var before = Long.MIN_VALUE
    for (i in 0 until 400) {
      val count = if (i % 2 == 0) 20 else block
      read += count
      val returned = 1_000_000 + us(read) + if (i < 9) 60_000L else 0L
      val start = clock.startUs(count, returned - us(count.toLong()), returned)!!
      assertTrue("read $i", start > before)
      before = start
    }
  }

  @Test fun veryShortReadsNeverGoBackwards() {
    val late = List(400) { if (it < 50) 40_000L else 0L }
    val starts = starts(late, count = 96)
    assertTrue(starts.zipWithNext().all { (a, b) -> b.second > a.second })
  }

  private companion object {
    /** Practice on a calm emulator, 2026-12-23, start 4 and start 5: the last 32 reads up to the one
     * where practice ended by itself. Lateness in µs to samples still waiting. */
    val START_4 = listOf(
      10296 to 577, 4619 to 344, 27476 to 804, 8226 to 542, 7771 to 532, 44057 to 1572, 9265 to 520,
      3326 to 313, 3032 to 306, 8149 to 542, 65945 to 2777, 0 to 42, 7974 to 533, 7740 to 531,
      21903 to 1159, 60712 to 2310, 12536 to 755, 6562 to -50, 14183 to 840, 7955 to 540,
      130731 to 5350, 157612 to 7388, 189066 to 9197, 140841 to 6292, 115861 to 4694, 53225 to 2715,
      123567 to 6038, 71438 to 3587, 99434 to 3545, 88760 to 4142, 97004 to 4815, 37788 to 1807
    )
    val START_5 = listOf(
      23759 to 1453, 2145 to 407, 0 to 373, 29078 to 1159, 30308 to 231, 32100 to 1866,
      17847 to 1282, 7170 to 498, 15974 to 1049, 25014 to 1422, 856 to 421, 15509 to 1061,
      42571 to 1924, 51273 to 1255, 36357 to 2168, 35567 to 1962, 18827 to 1040, 11020 to 861,
      22025 to 664, 24363 to 1524, 54125 to 756, 420452 to 20392, 360339 to 17597, 373776 to 18403,
      318054 to 15714, 260378 to 12959, 312369 to 15331, 357565 to 17593, 320500 to 15840,
      270057 to 13294, 254249 to 12614, 216136 to 10512
    )
    /** The late reads of the same two runs, ms; the last numbers of each, down to the end of the
     * backlog, are made up. The buffer held one second, so nothing was lost in it. */
    val BEHIND_A = listOf(
      130, 157, 189, 140, 114, 51, 120, 67, 96, 82, 89, 29, 207, 180, 150, 120, 90, 60, 30)
    val BEHIND_B = listOf(54, 420, 360, 371, 315, 256, 307, 351, 314, 262, 245, 206, 172, 140, 100, 60)
    /** A tuner run on an emulator, 2026-12-23: change of the lateness from read to read, µs. */
    val MEASURED = longArrayOf(
      0, -35295, 9127, -11063, 101014, -68175, -41457, 9908, 400, 8103, -20194, 76489, -60351,
      25010, -16560, -11559, -15226, 6185, 31208, 13669, -9277, -32219, -3328, 6089, -4610,
      41769, -22954, 210001, -24556, -49411, -58570, -60245, -42677, 6463, 47204, -46670, 6375,
      -1589, 20428, -12959, 5334, -10446, 127110, -74273, -55020, -7571, 36930, -10367, 102381,
      -57105, -50982, -5235, 9107, -398, -22707, 4448, 6445, 2817, -6326, 18588, -26551, 28756,
      -27156, 155759, -77158, -73930, -11113, 2261, 3078, 24245, -8281, -15921, 12633, 25291,
      7427, -8512, -27341, -1259, -10210, 31279, -22866, 13670, -26065, 4589, 18295, -5345,
      -2198, 1857, 15779, 136413, -84256, -67914, 8365, -22749, 20558, -1646
    )
  }
}
