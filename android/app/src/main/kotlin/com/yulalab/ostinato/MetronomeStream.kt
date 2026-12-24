package com.yulalab.ostinato

/** F2.2: one endless click stream. Beat `n` starts at stream frame `n * framesPerBeat`
 * (Dart reference: lib/app/practice/loop/metronome.dart, ClickTrackRenderer). The click is a
 * 6 kHz burst, above the <=4 kHz onset band (E50 M1), so it never marks playbackActive. */
internal class MetronomeStreamSpec(
  val sampleRate: Int,
  val framesPerBeat: Int,
  val beatsPerBar: Int,
  val accent: FloatArray,
  val beat: FloatArray,
  val leadInMs: Int,
  /** Distance between the clicks of each bar in half beats: 2 = every quarter, 3 = every dotted
   * quarter (6/8). After [leadClicks] the bars of [loopClicks] repeat without end. */
  val leadClicks: IntArray = IntArray(0),
  val loopClicks: IntArray = intArrayOf(2),
) {
  fun spacingOf(bar: Long): Int = if (bar < leadClicks.size) leadClicks[bar.toInt()]
    else loopClicks[((bar - leadClicks.size) % loopClicks.size).toInt()]

  val isValid: Boolean get() {
    fun click(c: FloatArray) = c.isNotEmpty() && c.size < framesPerBeat &&
      c.all { it.isFinite() && kotlin.math.abs(it) <= 1f }
    return (sampleRate == 44100 || sampleRate == 48000) &&
      framesPerBeat >= sampleRate * 60 / 300 && framesPerBeat <= sampleRate * 60 / 20 &&
      beatsPerBar in 1..12 && loopClicks.isNotEmpty() &&
      leadClicks.size + loopClicks.size <= 1024 &&
      (leadClicks + loopClicks).all { (it == 2 || it == 3) && beatsPerBar * 2 % it == 0 } &&
      leadInMs in 0..2000 && click(accent) && click(beat)
  }
}

/** Hardware-free renderer, the Kotlin port of the Dart reference. */
internal class MetronomeStreamRenderer(private val spec: MetronomeStreamSpec) {
  /** Adds stream frames [startFrame, startFrame + out.size) into [out]. */
  fun render(startFrame: Long, out: FloatArray) {
    val barFrames = spec.framesPerBeat.toLong() * spec.beatsPerBar
    val end = startFrame + out.size
    // The last click of the bar before may still be sounding.
    var bar = maxOf(0L, startFrame / barFrames - 1)
    while (bar * barFrames < end) {
      for (tick in 0 until spec.beatsPerBar * 2 step spec.spacingOf(bar)) {
        val click = if (tick == 0) spec.accent else spec.beat
        val at = bar * barFrames + tick.toLong() * spec.framesPerBeat / 2
        val from = maxOf(at, startFrame)
        val to = minOf(at + click.size, end)
        var f = from
        while (f < to) {
          out[(f - startFrame).toInt()] += click[(f - at).toInt()]
          f++
        }
      }
      bar++
    }
  }
}
