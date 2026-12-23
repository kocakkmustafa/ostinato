package com.yulalab.ostinato

/**
 * Gives every buffer of one recording its place on the capture clock (System.nanoTime, µs).
 *
 * A blocking read can only return too late, never too early, and a late one is followed by quick
 * ones. So the place comes from the number of samples read so far, tied to the clock by the reads
 * that were least late. Sound that waited before the first read is read in quick turns, each one
 * less late than the one before; the clock settles only after that. Later, a reader that stays
 * behind is late as well, but its sound is still waiting.
 *
 * Whether sound was lost is told by the recorder's own count ([RecorderClock], see [recorderAt]):
 * however late the reads are, the clock moves in one step only where that count does, or when more
 * is unread than the buffer holds. Without a usable count, sound counts as lost only when all of
 * [WINDOW_MS] is late although the buffer was found empty in it, and the lateness has then not
 * fallen for another [SETTLE_MS]: while it falls, waiting sound is still being read.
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
  private val recorder = RecorderClock(sampleRate)
  private val losses = java.util.ArrayDeque<RecorderClock.Loss>()
  private var leadUs: Long? = null // this clock less the recorder's: the least late read
  private var owedUs = 0L // moved on for a full buffer, not yet seen in the recorder's count
  private var lateUs: Long? = null // where the clock would move to, while its lateness still falls
  private var lateFrom = 0L

  private fun us(count: Long) = count * 1_000_000 / sampleRate

  /** No recorded sound was waiting at [atUs], when [readSoFar] samples of the next buffer were read. */
  fun emptyAt(readSoFar: Int, atUs: Long) {
    val at = samples + readSoFar
    // Asked again at the same place, the first answer is the least late one.
    if (empties.lastOrNull()?.atSample == at) return
    empties.addLast(Empty(atUs - us(at), at))
  }

  /** Asked before a read: what the recorder says about itself at [nowUs]; null when it can not say. */
  fun recorderAt(position: RecorderPosition?, nowUs: Long) {
    recorder.observe(position, nowUs)?.let(losses::addLast)
  }

  /** [count] samples whose blocking read was called at [calledUs] and returned at [returnedUs].
   * Null while the clock settles: the first read is often late and would put the whole recording
   * in the wrong place. */
  fun startUs(count: Int, calledUs: Long, returnedUs: Long): Long? {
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
    val byCount = recorder.originUs
    var leastLate = minOf(recent.minOf { it.offsetUs },
      empties.minOfOrNull { it.offsetUs } ?: Long.MAX_VALUE)
    // Nothing is read before it was recorded: the buffer was "empty" before the recording began.
    if (!settled && byCount != null) leastLate = maxOf(leastLate, byCount)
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
    // Never more than half of the buffer before, so that no buffer starts before another.
    val step = minOf(STEP_US, us(lastCount.toLong()) / 2)
    val origin = when {
      known == null || !settled -> { losses.clear(); leastLate }
      byCount != null -> byCount(known, byCount, leastLate, overflow, before, step)
      overflow - known > HOLE_US -> {
        // What was measured before the loss says nothing about the clock after it.
        forgetReads()
        overflow
      }
      whole && leastLate - known > HOLE_US -> if (stoppedFalling(leastLate)) leastLate else known
      // The two clocks drift apart slowly; a small step stays under every limit in Dart.
      leastLate < known || whole -> known + (leastLate - known).coerceIn(-step, step)
      else -> known
    }
    if (byCount == null) { leadUs = null; owedUs = 0; losses.clear() }
    if (leastLate - origin <= HOLE_US) lateUs = null
    originUs = origin
    lastCount = count
    return if (settled) origin + us(before) else null
  }

  /** The place by the recorder's own count [countUs]; the reads only say how far this clock is behind
   * it, so that late reads never move it on. */
  private fun byCount(
    known: Long, countUs: Long, leastLate: Long, overflow: Long, before: Long, step: Long,
  ): Long {
    // Losses the reader has not come to yet: these samples still belong before them.
    var ahead = 0L
    var lost = 0L
    while (losses.isNotEmpty() && losses.first().atSample <= before) lost += losses.removeFirst().byUs
    for (loss in losses) ahead += loss.byUs
    val here = countUs - ahead
    if (lost != 0L) owedUs = maxOf(0, owedUs - maxOf(0, lost))
    val first = leadUs == null
    var lead = leadUs ?: maxOf(0, known - here - owedUs)
    // What was read before a loss says nothing about the clock after it.
    if (lost != 0L) forgetReads() else lead = minOf(lead, maxOf(0, leastLate - here - owedUs))
    leadUs = lead
    // A full buffer that the count does not show (it may count lost samples as well).
    if (!recorder.uncertain && losses.isEmpty() && overflow - known > HOLE_US) {
      owedUs += overflow - known
      forgetReads()
      return overflow
    }
    val target = here + lead + owedUs
    return if (target - known > HOLE_US && (lost > 0 || first)) target
    else known + (target - known).coerceIn(-step, step)
  }

  private fun forgetReads() {
    recent.clear()
    empties.clear()
    recentSamples = 0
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
