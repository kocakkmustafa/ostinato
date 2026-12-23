package com.yulalab.ostinato

import org.junit.Assert.assertEquals
import org.junit.Test

class BluetoothKeyboardsTest {
  private class FakeLink : BluetoothLink {
    var paired = linkedSetOf("AA", "BB")
    var refuses = false
    val asked = mutableListOf<String>()
    val answers = mutableListOf<(AutoCloseable?) -> Unit>()
    override fun paired(): Set<String> = paired
    override fun open(address: String, opened: (AutoCloseable?) -> Unit) {
      asked += address
      if (refuses) throw SecurityException("no")
      answers += opened
    }
    override fun isConnected(address: String) = true
  }

  private val link = FakeLink()
  private val later = mutableListOf<Pair<Long, () -> Unit>>()
  private val keyboards = BluetoothKeyboards(link) { ms, work -> later += ms to work }
  private val closed = mutableListOf<String>()

  private fun answer(index: Int, name: String) = link.answers[index](AutoCloseable { closed += name })
  private fun pass(ms: Long) {
    val due = later.filter { it.first == ms }
    later.removeAll(due)
    due.forEach { it.second() }
  }

  @Test fun bothChosenKeyboardsAreHeldUntilTheEnd() {
    keyboards.start()
    assertEquals(listOf("AA", "BB"), link.asked)
    answer(0, "a")
    answer(1, "b")
    keyboards.appeared("AA")
    keyboards.appeared("BB")
    pass(BluetoothKeyboards.APPEAR_MS)
    assertEquals(emptyList<String>(), closed)
    keyboards.stop()
    assertEquals(listOf("a", "b"), closed)
  }

  @Test fun aLostKeyboardIsAskedForAgainTheOtherStays() {
    keyboards.start()
    answer(0, "a")
    answer(1, "b")
    keyboards.lost("AA")
    assertEquals(listOf("a"), closed)
    pass(BluetoothKeyboards.RETRY_MS)
    assertEquals(listOf("AA", "BB", "AA"), link.asked)
  }

  @Test fun noAnswerARefusalAndAKeyboardThatDoesNotShowUpAreTriedAgain() {
    link.paired = linkedSetOf("AA")
    keyboards.start()
    link.answers[0](null)
    pass(BluetoothKeyboards.RETRY_MS)
    link.refuses = true
    later.clear()
    keyboards.lost("AA")
    pass(BluetoothKeyboards.RETRY_MS)
    link.refuses = false
    pass(BluetoothKeyboards.RETRY_MS)
    assertEquals(4, link.asked.size)
    pass(BluetoothKeyboards.APPEAR_MS)
    pass(BluetoothKeyboards.RETRY_MS)
    assertEquals(5, link.asked.size)
    // The answer to the try before comes too late and is let go.
    answer(2, "late")
    assertEquals(listOf("late"), closed)
  }

  @Test fun nothingIsAskedForAfterTheEndAndOnceAfterAQuickReturn() {
    link.paired = linkedSetOf("AA")
    keyboards.start()
    keyboards.lost("AA")
    keyboards.stop()
    pass(BluetoothKeyboards.RETRY_MS)
    assertEquals(1, link.asked.size)
    answer(0, "late")
    assertEquals(listOf("late"), closed)
    keyboards.start()
    keyboards.lost("AA")
    keyboards.stop()
    keyboards.start()
    pass(BluetoothKeyboards.RETRY_MS)
    assertEquals(3, link.asked.size)
  }

  @Test fun aNewlyChosenOneStartsAnewUnlessItIsThere() {
    link.paired = linkedSetOf("AA")
    keyboards.start()
    answer(0, "a")
    keyboards.chosen("AA")
    assertEquals(listOf("a"), closed)
    assertEquals(2, link.asked.size)
    keyboards.appeared("AA")
    keyboards.chosen("AA")
    assertEquals(2, link.asked.size)
  }

  @Test fun forgottenKeyboardsAreLetGoAndNotAskedForAgain() {
    keyboards.start()
    answer(0, "a")
    keyboards.lost("BB")
    link.paired.clear()
    keyboards.forgetAll()
    assertEquals(listOf("a"), closed)
    pass(BluetoothKeyboards.RETRY_MS)
    pass(BluetoothKeyboards.APPEAR_MS)
    assertEquals(2, link.asked.size)
  }
}
