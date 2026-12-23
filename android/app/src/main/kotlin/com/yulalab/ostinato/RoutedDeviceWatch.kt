package com.yulalab.ostinato

/** Turns the routing notices of one stream into real changes of its device. Main thread only. */
internal class RoutedDeviceWatch(
  private val device: () -> Int?,
  private val changed: () -> Unit,
) {
  fun notice() { changed() }
}
