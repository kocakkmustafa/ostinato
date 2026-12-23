package com.yulalab.ostinato

/**
 * Turns the routing notices of one stream into real changes of its device. Main thread only.
 *
 * Android also sends a notice right after a start, for the device the stream already uses. Only
 * another device is a change. No device at all is a passing state: unplugging ends on another
 * one, and a recorder without any fails its next read.
 */
internal class RoutedDeviceWatch(
  private val device: () -> Int?,
  private val changed: () -> Unit,
) {
  private var known = device()

  fun notice() {
    val now = device() ?: return
    if (now == known) return
    val first = known == null
    known = now
    if (!first) changed()
  }
}
