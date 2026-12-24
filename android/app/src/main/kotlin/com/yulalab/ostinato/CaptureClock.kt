package com.yulalab.ostinato

/**
 * Gives every buffer of one recording its place on the capture clock (System.nanoTime, µs).
 *
 * A blocking read can only return too late, never too early, and a late one is followed by quick
 * ones. So the place comes from the number of samples read so far, tied to the clock by the reads
 * that were least late. Sound that waited before the first read is read in quick turns, each one
 * less late than the one before; the clock settles only after that. Later, a reader that stays
 * behind is late as well, but its sound is still waiting. Sound has really been lost only when
 * all of [WINDOW_MS] is late although the buffer was found empty in it and the lateness has not
 * fallen any more for [SETTLE_MS] (while it falls, waiting sound is still being read: a buffer can
 * look empty although the device holds more), or when more is unread
 * than the buffer holds: what is above that is gone, however long the reader stays behind. Then
 * the clock moves in one step, and the hole shows.
 */
internal class CaptureClock(
  private val sampleRate: Int, settleMs: Int, bufferFrames: Int = sampleRate,
) {
  private class Read(val offsetUs: Long, val samples: Int)
  private class Empty(val offsetUs: Long, val atSample: Long)

  private val settleSamples = settleMs.toLong() * sampleRate / 1000
  private val windowSamples = WINDOW_MS * sampleRate / 1000
  private val recent = java.util.ArrayDeque<Read>()
  private val empties = java.util.ArrayDeque<Empty>()
  private val bufferUs = us(bufferFrames.toLong())
  private var recentSamples = 0L
  private var samples = 0L
  private var lastCount = 0
  private var originUs: Long? = null // clock time of sample 0
  private var settlingFrom = 0L // sample from which the lateness stopped falling
  private var settled = settleMs == 0
  private var lateUs: Long? = null // where the clock would move to while its lateness still falls
  private var lateFrom = 0L
  private var owed = false // the move is due, but waiting sound was being read just then
  private var lastReadUs = Long.MIN_VALUE // how late the read before was

  private fun us(count: Long) = count * 1_000_000 / sampleRate

  /** No recorded sound was waiting at [atUs], when [readSoFar] samples of the next buffer were read. */
  fun emptyAt(readSoFar: Int, atUs: Long) {
    val at = samples + readSoFar
    // Before the first sample "empty" only says that the recording has not begun yet.
    if (at == 0L) return
    // Asked again at the same place, the first answer is the least late one.
    if (empties.lastOrNull()?.atSample == at) return
    empties.addLast(Empty(atUs - us(at), at))
  }

  /** [count] samples whose blocking read was called at [calledUs] and returned at [returnedUs].
   * Null while the clock settles: the first read is often late and would put the whole recording
   * in the wrong place. */
  fun startUs(count: Int, calledUs: Long, returnedUs: Long): Long? {
    val before = samples
    samples += count
    val readUs = returnedUs - us(samples)
    // Less late than the one before: waiting sound is being read right now, so the clock does not move on this read.
    val catchingUp = readUs + DRAIN_US < lastReadUs
    lastReadUs = readUs
    recent.addLast(Read(readUs, count))
    recentSamples += count
    while (recentSamples - recent.first().samples >= windowSamples) {
      recentSamples -= recent.removeFirst().samples
    }
    while (empties.isNotEmpty() && empties.first().atSample < samples - windowSamples) {
      empties.removeFirst()
    }
    val leastLate = minOf(recent.minOf { it.offsetUs },
      empties.minOfOrNull { it.offsetUs } ?: Long.MAX_VALUE)
    // Without empty moments the reader may just be behind: no reason to move the clock on.
    val whole = recentSamples >= windowSamples && empties.size >= MIN_EMPTIES
    val known = originUs
    if (!settled) {
      if (known != null && known - leastLate > DRAIN_US) settlingFrom = before
      settled = before - settlingFrom >= settleSamples && empties.any { it.atSample >= settlingFrom }
    }
    // The clock can not be earlier than this: what was unread at one moment, less a full buffer. When
    // the read returns, its own samples have left the buffer, perhaps long before.
    val overflow = maxOf(calledUs - us(before), returnedUs - us(samples)) - bufferUs
    lateUs.let { if (it == null || leastLate < it - DRAIN_US) owed = false }
    val origin = when {
      known == null || !settled -> leastLate
      overflow - known > HOLE_US -> {
        // What was measured before the loss says nothing about the clock after it.
        recent.clear()
        empties.clear()
        recentSamples = 0
        overflow
      }
      (whole || owed) && leastLate - known > HOLE_US -> {
        val due = stoppedFalling(leastLate)
        owed = due && catchingUp
        if (due && !catchingUp) leastLate else known
      }
      // The two clocks drift apart slowly; a small step stays under every limit in Dart.
      leastLate < known || whole -> {
        // Never more than half of the buffer before, so that no buffer starts before another.
        val step = minOf(STEP_US, us(lastCount.toLong()) / 2)
        known + (leastLate - known).coerceIn(-step, step)
      }
      else -> known
    }
    // A disturbance that is over, or without any empty moment left, says nothing about the next one.
    if (empties.isEmpty() || leastLate - origin <= HOLE_US) lateUs = null
    originUs = origin
    lastCount = count
    return if (settled) origin + us(before) else null
  }

  /** True when the least late read has not become less late for [SETTLE_MS]. */
  private fun stoppedFalling(leastLate: Long): Boolean {
    val lowest = lateUs
    if (lowest == null || leastLate < lowest - DRAIN_US) {
      lateUs = leastLate
      lateFrom = samples
    }
    return samples - lateFrom >= SETTLE_MS.toLong() * sampleRate / 1000
  }

  companion object {
    const val SETTLE_MS = 340
    const val WINDOW_MS = 1_000L
    /** The same limit as AudioContinuity in Dart. */
    const val HOLE_US = 20_000L
    const val STEP_US = 1_000L
    /** One empty moment can itself be seen late; that many in a row cannot. */
    const val MIN_EMPTIES = 3
    /** A read this much less late than all before: sound that waited is still being read. */
    const val DRAIN_US = 5_000L
  }
}
