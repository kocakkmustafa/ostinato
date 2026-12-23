package com.yulalab.ostinato

import kotlin.math.abs

/** Where the recorder itself says it is: sample [frames] was recorded at [timeUs] (System.nanoTime, µs). */
internal class RecorderPosition(val frames: Long, val timeUs: Long)

/**
 * The recorder's own count of samples, tied to the clock: the time of sample 0.
 *
 * A late reader does not touch it, so it tells late reads from lost sound: when sound is lost,
 * every later sample was recorded later than its number says, and [originUs] steps on. Not every
 * phone has a usable count. It is used only while the answers agree; [originUs] is null otherwise.
 */
internal class RecorderClock(private val sampleRate: Int) {
  private class Stamp(val originUs: Long, val frames: Long)

  /** From sample [atSample] on, the recording is [byUs] later: that much sound is missing there. */
  class Loss(val atSample: Long, val byUs: Long)

  private val differing = ArrayList<Stamp>()
  private var lastFrames = -1L
  private var agreeingFrames = 0L

  /** Clock time of sample 0, for the newest samples; null = the recorder's count is not usable. */
  var originUs: Long? = null
    private set

  /** The last answers disagree with [originUs]; the next ones show whether sound was lost. */
  val uncertain: Boolean get() = originUs != null && differing.isNotEmpty()

  /** The answer [position] at [nowUs], or null when the recorder gave none. */
  fun observe(position: RecorderPosition?, nowUs: Long): Loss? {
    val known = originUs
    if (position == null || position.frames <= 0 || position.frames < lastFrames ||
      nowUs - position.timeUs !in -EARLY_US..MAX_AGE_US) {
      return reject()
    }
    // The same answer again says nothing new.
    if (position.frames == lastFrames) return null
    lastFrames = position.frames
    val origin = position.timeUs - position.frames * 1_000_000 / sampleRate
    if (known != null && abs(origin - known) <= AGREE_US) {
      differing.clear()
      rejected = 0
      agreeingFrames = position.frames
      originUs = known + (origin - known).coerceIn(-DRIFT_US, DRIFT_US)
      return null
    }
    differing.add(Stamp(origin, position.frames))
    val last = differing.takeLast(MIN_AGREEING)
    val low = last.minOf { it.originUs }
    if (last.size < MIN_AGREEING || last.maxOf { it.originUs } - low > AGREE_US) {
      if (differing.size >= MAX_DIFFERING) forget()
      return null
    }
    differing.clear()
    rejected = 0
    val before = agreeingFrames
    agreeingFrames = position.frames
    originUs = low
    return if (known == null) null else Loss(before, low - known)
  }

  private var rejected = 0

  private fun reject(): Loss? {
    if (++rejected >= MAX_DIFFERING) forget()
    return null
  }

  private fun forget() {
    originUs = null
    differing.clear()
    rejected = 0
    lastFrames = -1
  }

  companion object {
    /** Answers this close say the same (the desk's six starts: 0.0 ms apart). Half of the hole limit. */
    const val AGREE_US = CaptureClock.HOLE_US / 2
    const val MIN_AGREEING = 3
    /** So many answers without agreement or without a value: do without the recorder's count. */
    const val MAX_DIFFERING = 8
    const val DRIFT_US = 500L
    const val EARLY_US = 5_000L
    const val MAX_AGE_US = 1_000_000L
  }
}
