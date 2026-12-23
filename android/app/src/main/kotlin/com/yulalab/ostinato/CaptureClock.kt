package com.yulalab.ostinato

/** Gives every buffer of one recording its place on the capture clock (System.nanoTime, µs). */
internal class CaptureClock(private val sampleRate: Int, private val settleMs: Int) {
  /** [count] samples whose blocking read returned at [returnedUs]. Null: not to be used yet. */
  fun startUs(count: Int, returnedUs: Long): Long? =
    returnedUs - count.toLong() * 1_000_000 / sampleRate

  companion object {
    const val SETTLE_MS = 340
  }
}
