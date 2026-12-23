package com.yulalab.ostinato

/**
 * Turns the routing notices of one stream into real changes of its device. Main thread only.
 *
 * Android also sends a notice right after a start, for the device the stream already uses. Only
 * another device, or none any more, is a change.
 */
internal class RoutedDeviceWatch(
  private val device: () -> Int?,
  private val changed: () -> Unit,
) {
  private var known = device()

  fun notice() {
    val now = device()
    if (now == known) return
    val first = known == null
    known = now
    if (!first) changed()
  }
}
