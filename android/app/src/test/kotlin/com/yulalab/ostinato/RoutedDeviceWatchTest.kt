package com.yulalab.ostinato

import org.junit.Assert.*
import org.junit.Test

/** Android also sends a routing notice that names the device the stream already uses. */
class RoutedDeviceWatchTest {
  private fun changes(first: Int?, vararg notices: Int?): Int {
    var device = first
    var changes = 0
    val watch = RoutedDeviceWatch({ device }) { changes++ }
    for (next in notices) { device = next; watch.notice() }
    return changes
  }

  @Test fun aNoticeForTheSameDeviceIsNoChange() = assertEquals(0, changes(2, 2, 2))

  @Test fun theFirstKnownDeviceIsNoChange() = assertEquals(0, changes(null, null, 2, 2))

  @Test fun anotherDeviceIsAChange() {
    assertEquals(1, changes(2, 2, 5))
    assertEquals(2, changes(2, 5, 5, 2))
    assertEquals(1, changes(null, 2, 5))
  }

  @Test fun aPassingGapIsNoChangeButAnotherDeviceAfterItIs() {
    assertEquals(0, changes(2, null, 2))
    assertEquals(1, changes(2, null, 5))
  }
}
