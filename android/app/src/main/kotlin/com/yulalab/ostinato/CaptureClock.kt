package com.yulalab.ostinato

/**
 * Gives every buffer of one recording its place on the capture clock (System.nanoTime, µs).
 *
 * A blocking read can only return too late, never too early, and a late one is followed by quick
 * ones. So the place comes from the number of samples read so far, tied to the clock by the reads
 * that were least late. Sound that waited before the first read is read in quick turns, each one
 * less late than the one before; the clock settles only after that. Later, a reader that stays
 * behind is late as well, but its sound is still waiting. Only when all of [WINDOW_MS] is late
 * although the buffer was found empty in it, or later than the buffer can hold, has sound really
 * been lost: then the clock moves in one step, and the hole shows.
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

  private fun us(count: Long) = count * 1_000_000 / sampleRate

  /** No recorded sound was waiting at [atUs], when [readSoFar] samples of the next buffer were read. */
  fun emptyAt(readSoFar: Int, atUs: Long) {
    val at = samples + readSoFar
    empties.addLast(Empty(atUs - us(at), at))
  }

  /** [count] samples whose blocking read returned at [returnedUs]. Null while the clock settles:
   * the first read is often late and would put the whole recording in the wrong place. */
  fun startUs(count: Int, returnedUs: Long): Long? {
    val before = samples
    samples += count
    recent.addLast(Read(returnedUs - us(samples), count))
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
    val origin = when {
      known == null || !settled -> leastLate
      leastLate - known > (if (whole) HOLE_US else bufferUs + HOLE_US) -> leastLate
      // The two clocks drift apart slowly; a small step stays under every limit in Dart.
      leastLate < known || whole -> {
        // Never more than half of the buffer before, so that no buffer starts before another.
        val step = minOf(STEP_US, us(lastCount.toLong()) / 2)
        known + (leastLate - known).coerceIn(-step, step)
      }
      else -> known
    }
    originUs = origin
    lastCount = count
    return if (settled) origin + us(before) else null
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
