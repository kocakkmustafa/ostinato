package com.yulalab.ostinato

import org.junit.Assert.*
import org.junit.Test
import kotlin.math.abs

/** Six practice starts recorded on the Android emulator, 2026-12-23, read by read. In five of them
 * practice ended by itself although the recorder's own count shows that no sample was lost. */
class CaptureClockReplayTest {
  /** One read; when no sound waited in it, [emptyAt] is that moment and [waiting] what was read before. */
  private class Row(
    val called: Long, val returned: Long, val waiting: Int, val frames: Long, val stamp: Long,
    val emptyAt: Long = called,
  )

  private val rate = 48000
  private val block = 4096
  private fun us(samples: Long) = samples * 1_000_000 / rate

  private fun run(name: String) = javaClass.getResourceAsStream("/capture/$name.txt")!!
    .bufferedReader().readLines().filter { !it.startsWith("#") && it.isNotBlank() }.map { line ->
      val n = line.trim().split(" ").map { it.toLong() }
      Row(n[0], n[1], n[2].toInt(), n[4], n[5], n[3])
    }

  /** Starts of the buffers (read number, µs); [counted] = the recorder answers. */
  private fun starts(
    rows: List<Row>, counted: Boolean = true, settleMs: Int = CaptureClock.SETTLE_MS,
  ): List<Pair<Int, Long>> {
    val clock = CaptureClock(rate, settleMs)
    return rows.mapIndexedNotNull { i, row ->
      clock.recorderAt(
        if (counted && row.frames >= 0) RecorderPosition(row.frames, row.stamp) else null, row.called)
      if (row.waiting >= 0) clock.emptyAt(row.waiting, row.emptyAt)
      clock.startUs(block, row.called, row.returned)?.let { i to it }
    }
  }

  /** How far each buffer is from the place its number gives, seen from the one before. */
  private fun steps(starts: List<Pair<Int, Long>>) =
    starts.zipWithNext { a, b -> b.second - a.second - us((b.first - a.first).toLong() * block) }

  private fun holes(starts: List<Pair<Int, Long>>) = steps(starts).filter { abs(it) > CaptureClock.HOLE_US }

  /** [lostUs] of sound is lost right before read [at]: all after it is recorded and read that much later. */
  private fun withLoss(rows: List<Row>, at: Int, lostUs: Long) = rows.mapIndexed { i, r ->
    val after = if (i > at) lostUs else 0L
    Row(r.called + after, r.returned + if (i >= at) lostUs else 0L, r.waiting, r.frames, r.stamp + after,
      r.emptyAt + after)
  }

  /** The steps larger than a drift, by practice start. */
  private fun tooFar(names: List<String>, counted: Boolean) = names.mapNotNull { name ->
    val far = steps(starts(run(name), counted)).filter { abs(it) > CaptureClock.STEP_US + 1 }
    if (far.isEmpty()) null else "$name $far"
  }.joinToString()

  private val names = listOf("ref-1", "calm-1", "calm-2", "calm-3", "calm-4", "calm-5")

  @Test fun theRecordedPracticeStartsHaveNoHole() {
    for (name in names) assertTrue(name, steps(starts(run(name))).isNotEmpty())
    assertEquals("", tooFar(names, counted = true))
  }

  /** calm-3 "saw" an empty buffer 163 ms before the recording began. */
  @Test fun noBufferLiesBeforeItsOwnRecording() {
    for (name in names) {
      val rows = run(name)
      val stamp = rows.last { it.frames > 0 }
      val origin = stamp.stamp - us(stamp.frames)
      for ((i, start) in starts(rows)) {
        val behind = start - us(i.toLong() * block) - origin
        assertTrue("$name read $i: $behind", behind >= -CaptureClock.STEP_US && behind <= 60_000)
      }
    }
  }

  @Test fun waitingSoundIsNoHoleWithoutTheCountEither() {
    // Not calm-3: its first "empty" moment lies before the recording, which only the count can tell.
    assertEquals("", tooFar(names - "calm-3", counted = false))
  }

  @Test fun aRealLossOfTheSameSizeIsFoundInTheRecordedStarts() {
    for (lostMs in listOf(31L, 48L, 174L, 530L)) for (name in listOf("ref-1", "calm-2", "calm-5")) {
      val holes = holes(starts(withLoss(run(name), 20, lostMs * 1000)))
      assertEquals("$name $lostMs: $holes", 1, holes.size)
      assertEquals("$name $lostMs", lostMs * 1000.0, holes.single().toDouble(), 2_000.0)
    }
  }

  @Test fun aRealLossIsFoundWithoutTheCountToo() {
    for (name in listOf("calm-2", "calm-5")) {
      val holes = holes(starts(withLoss(run(name), 60, 174_000), counted = false))
      assertEquals("$name $holes", 1, holes.size)
      assertEquals(name, 174_000.0, holes.single().toDouble(), 40_000.0)
    }
  }

  /** A made-up run: each read returns [late] µs after its last sample was recorded. */
  private fun made(late: List<Long>, origin: (Long) -> Long = { 1_000_000L }): List<Row> {
    var called = 1_000_000L
    return late.mapIndexed { i, l ->
      val end = (i + 1L) * block
      val row = called
      val returned = maxOf(called, origin(end) + us(end) + l)
      val frames = maxOf(1L, (called - origin(end)) * rate / 1_000_000)
      val waiting = frames - i.toLong() * block
      called = returned
      Row(row, returned, if (waiting < block) maxOf(0, waiting).toInt() else -1, frames, origin(end) + us(frames))
    }
  }

  @Test fun latenessLongerThanTheWindowIsNoLoss() {
    val steps = steps(starts(made(List(20) { 5_000L } + List(60) { 300_000L } + List(40) { 5_000L })))
    assertTrue("$steps", steps.all { abs(it) <= CaptureClock.STEP_US + 1 })
  }

  @Test fun latenessThatNeverEndsIsNoLossWhenTheRecorderSaysSo() {
    val steps = steps(starts(made(List(20) { 5_000L } + List(400) { 150_000L })))
    assertTrue("$steps", steps.all { abs(it) <= CaptureClock.STEP_US + 1 })
  }

  @Test fun aSlowlyDriftingRecorderIsFollowedWithoutAHole() {
    for (drift in listOf(-200, 200)) { // parts per million
      val starts = starts(made(List(2_000) { 5_000L }) { 1_000_000L + us(it) * drift / 1_000_000 })
      assertTrue(steps(starts).all { abs(it) <= CaptureClock.STEP_US + 1 })
      val (i, start) = starts.last()
      val end = us(i.toLong() * block)
      assertEquals(1_000_000.0 + end + end * drift / 1_000_000, start.toDouble(), 7_000.0)
    }
  }

  /** More is unread than the buffer holds, but the count, which counts lost samples too, is steady. */
  @Test fun aFullBufferIsALossEvenWhenTheCountIsSteady() {
    val holes = holes(starts(made(List(20) { 5_000L } + List(10) { 1_300_000L })))
    assertEquals("$holes", 1, holes.size)
    assertEquals(300_000.0, holes.single().toDouble(), 90_000.0)
  }

  @Test fun aRecorderThatAnswersNonsenseIsNotUsed() {
    val rows = made(List(80) { (it % 4) * 3_000L })
    val plain = starts(rows, counted = false)
    val far = rows.map { Row(it.called, it.returned, it.waiting, it.frames, it.stamp + 40_000_000) }
    val wild = rows.mapIndexed { i, r ->
      Row(r.called, r.returned, r.waiting, r.frames, r.stamp - (i * 37 % 11) * 30_000L)
    }
    val stuck = rows.map { Row(it.called, it.returned, it.waiting, 1, 1_000_000) }
    for (bad in listOf(far, wild, stuck)) assertEquals(plain, starts(bad))
  }

  @Test fun aCountThatStopsForAWhileLeavesTheClockWhereItIs() {
    val rows = made(List(80) { (it % 4) * 3_000L })
      .mapIndexed { i, r -> if (i in 30..50) Row(r.called, r.returned, r.waiting, -1, 0) else r }
    assertTrue(steps(starts(rows)).all { abs(it) <= CaptureClock.STEP_US + 1 })
  }
}
