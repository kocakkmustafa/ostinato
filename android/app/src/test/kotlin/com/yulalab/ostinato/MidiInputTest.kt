package com.yulalab.ostinato

import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.media.midi.MidiDeviceInfo
import android.media.midi.MidiManager
import android.os.Bundle
import android.os.Handler
import io.flutter.plugin.common.EventChannel
import org.junit.Assert.*
import org.junit.Test
import org.mockito.Mockito.mock
import org.mockito.Mockito.`when`

class MidiInputTest {
  private class FakeSystem : MidiSystem {
    var available = true
    var connected = listOf<MidiDeviceEntry>()
    var added: ((MidiDeviceEntry) -> Unit)? = null
    var removed: ((Int) -> Unit)? = null
    var failWatch = false
    var failOpen = false
    /** Null: the answer to open() waits in [waiting]. */
    var openResult: (() -> AutoCloseable?)? = { AutoCloseable { closed++ } }
    val waiting = mutableListOf<(AutoCloseable?) -> Unit>()
    val listeners = mutableMapOf<Int, MidiSystem.Listener>()
    var opens = 0
    var closed = 0

    override fun isAvailable() = available
    override fun watch(added: (MidiDeviceEntry) -> Unit, removed: (Int) -> Unit) {
      if (failWatch) throw SecurityException("no")
      this.added = added
      this.removed = removed
    }
    override fun unwatch() { added = null; removed = null }
    override fun devices() = connected
    override fun open(device: MidiDeviceEntry, listener: MidiSystem.Listener, opened: (AutoCloseable?) -> Unit) {
      if (failOpen) throw IllegalStateException("no")
      opens++
      listeners[device.id] = listener
      openResult?.let { opened(it()) } ?: waiting.add(opened)
    }
  }

  private class Sink : EventChannel.EventSink {
    val log = mutableListOf<String>()
    override fun success(event: Any?) {
      val e = event as Map<*, *>
      val bytes = (e["bytes"] as? ByteArray)?.joinToString(" ") { "%02x".format(it) }
      val radio = "bluetooth".takeIf { e["bluetooth"] == true }
      log += listOfNotNull(e["type"], e["id"], radio, bytes, (e["timeUs"] as Long?)?.let { "@$it" }).joinToString(" ")
    }
    override fun error(code: String, message: String?, details: Any?) { log += "error $code" }
    override fun endOfStream() = fail("the stream must stay open")
  }

  private val system = FakeSystem()
  private val sink = Sink()
  private val queue = mutableListOf<() -> Unit>()
  private val later = mutableListOf<() -> Unit>()
  private var nowNs = 1_000_000L
  private val input = MidiInput(system, { ms, work -> (if (ms == 0L) queue else later) += work }, { nowNs })
  private val keys = MidiDeviceEntry(7, "Keys", listOf(0))

  private fun runMain() { while (queue.isNotEmpty()) queue.removeAt(0)() }
  private fun runLater() { while (later.isNotEmpty()) later.removeAt(0)() }
  private fun play(vararg bytes: Int, at: Long = 0, device: Int = 7, output: Int = 0) =
    system.listeners.getValue(device).onBytes(output, ByteArray(bytes.size) { bytes[it].toByte() }, at)
  private fun start() {
    system.connected = listOf(keys)
    input.setVisible(true)
    input.onListen(null, sink)
  }

  @Test fun notesArriveInOrderWithTheirOwnTime() {
    start()
    play(0x90, 60, 80, at = 500_000)
    play(0x80, 60, 0, at = 600_000)
    runMain()
    assertEquals(listOf("ready", "connected 7:0", "bytes 7:0 90 3c 50 @500", "bytes 7:0 80 3c 00 @600"), sink.log)
  }

  @Test fun missingOrFutureTimeBecomesNow() {
    start()
    play(0x90, 60, 80, at = 0)
    play(0x80, 60, 0, at = 9_000_000)
    runMain()
    assertEquals(listOf("bytes 7:0 90 3c 50 @1000", "bytes 7:0 80 3c 00 @1000"), sink.log.drop(2))
  }

  @Test fun clockComesFourTimesASecondAtMostTheRestAlways() {
    start()
    play(0xF8)
    play(0xF8)
    play(0xFE)
    play(0xF8, 0x90, 60, 80)
    nowNs += 249_000_000
    play(0xF8)
    nowNs += 1_000_000
    play(0xF8)
    runMain()
    assertEquals(
      listOf("bytes 7:0 f8 @1000", "bytes 7:0 fe @1000", "bytes 7:0 f8 90 3c 50 @1000", "bytes 7:0 f8 @251000"),
      sink.log.drop(2),
    )
  }

  @Test fun pulledCableIsReportedAfterTheLastNoteAndNothingFollows() {
    start()
    play(0x90, 60, 80)
    runMain()
    play(0x90, 61, 80) // Still in the queue when the device goes.
    nowNs = 2_000_000
    system.removed!!(7)
    runMain()
    assertEquals(listOf("bytes 7:0 90 3c 50 @1000", "lost 7:0 @2000"), sink.log.drop(2))
    assertEquals(1, system.closed)
    system.removed!!(7)
    assertEquals(4, sink.log.size)
  }

  @Test fun pluggingInAgainOpensAgain() {
    start()
    system.removed!!(7)
    system.added!!(MidiDeviceEntry(8, "Keys", listOf(0)))
    play(0x90, 60, 80, device = 8)
    runMain()
    assertEquals(listOf("lost 7:0 @1000", "connected 8:0", "bytes 8:0 90 3c 50 @1000"), sink.log.drop(2))
  }

  @Test fun announcedTwiceIsOpenedOnceAndNoOutputIsNoSource() {
    start()
    system.added!!(keys)
    system.added!!(MidiDeviceEntry(9, "Lamp", emptyList()))
    assertEquals(1, system.opens)
    assertEquals(listOf("ready", "connected 7:0"), sink.log)
  }

  @Test fun aKeyboardWithoutANameIsShownByItsProductThenItsMaker() {
    fun of(name: String? = null, product: String? = null, maker: String? = null) =
      keyboardName(mapOf("name" to name, "product" to product, "manufacturer" to maker)::get)
    // A name stays exactly as it is, spaces included: measured delays are kept by it.
    assertEquals(KeyboardName(" Keys ", null), of(name = " Keys ", product = "P-1", maker = "Maker"))
    assertEquals(KeyboardName("P-1", "Maker\nP-1"), of(product = "P-1", maker = "Maker"))
    assertEquals(KeyboardName("P-1", "Maker\nP-1"), of(name = " ", product = "P-1", maker = "Maker"))
    // One of the two alone does not tell which model it is: "USB MIDI" may be anybody's.
    assertEquals(KeyboardName("P-1", ""), of(name = "", product = "P-1", maker = " "))
    assertEquals(KeyboardName("Maker", ""), of(product = " ", maker = "Maker"))
    assertEquals(KeyboardName("", ""), of())
  }

  /** As the virtual keyboard comes: `manufacturer` and `product`, no `name`. */
  @Test fun androidsListGivesAKeyboardWithoutANameItsProduct() {
    val properties = mock(Bundle::class.java)
    `when`(properties.getString("manufacturer")).thenReturn("Maker")
    `when`(properties.getString("product")).thenReturn("P-1")
    val port = mock(MidiDeviceInfo.PortInfo::class.java)
    `when`(port.type).thenReturn(MidiDeviceInfo.PortInfo.TYPE_OUTPUT)
    val info = mock(MidiDeviceInfo::class.java)
    `when`(info.id).thenReturn(7)
    `when`(info.type).thenReturn(MidiDeviceInfo.TYPE_USB)
    `when`(info.properties).thenReturn(properties)
    `when`(info.ports).thenReturn(arrayOf(port))
    val manager = mock(MidiManager::class.java)
    @Suppress("DEPRECATION")
    `when`(manager.devices).thenReturn(arrayOf(info))
    val packages = mock(PackageManager::class.java)
    `when`(packages.hasSystemFeature(PackageManager.FEATURE_MIDI)).thenReturn(true)
    val context = mock(Context::class.java)
    `when`(context.applicationInfo).thenReturn(mock(ApplicationInfo::class.java))
    `when`(context.packageManager).thenReturn(packages)
    `when`(context.getSystemService(Context.MIDI_SERVICE)).thenReturn(manager)
    assertEquals(
      listOf(MidiDeviceEntry(7, "P-1", listOf(0), model = "Maker\nP-1")),
      AndroidMidiSystem(context, mock(Handler::class.java)).devices(),
    )
  }

  @Test fun onlyAKeyboardWithoutANameIsReportedWithItsModel() {
    system.connected = listOf(keys, MidiDeviceEntry(8, "P-1", listOf(0), model = "Maker/P-1"))
    val events = mutableListOf<Any?>()
    input.setVisible(true)
    input.onListen(null, object : EventChannel.EventSink {
      override fun success(event: Any?) { events += event }
      override fun error(code: String, message: String?, details: Any?) = fail(code)
      override fun endOfStream() = Unit
    })
    assertEquals(
      listOf(
        mapOf("type" to "connected", "id" to "7:0", "name" to "Keys", "bluetooth" to false),
        mapOf("type" to "connected", "id" to "8:0", "name" to "P-1", "bluetooth" to false, "model" to "Maker/P-1"),
      ),
      events.drop(1),
    )
  }

  @Test fun twoOutputsAreTwoSources() {
    system.connected = listOf(MidiDeviceEntry(7, "Keys", listOf(0, 2)))
    input.setVisible(true)
    input.onListen(null, sink)
    play(0xFE, output = 2)
    runMain()
    system.removed!!(7)
    assertEquals(
      listOf("ready", "connected 7:0", "connected 7:2", "bytes 7:2 fe @1000", "lost 7:0 @1000", "lost 7:2 @1000"),
      sink.log,
    )
  }

  @Test fun backgroundClosesAndReturnOpensAgain() {
    start()
    play(0x90, 60, 80) // Waits in the queue; must not arrive after the suspension.
    input.setVisible(false)
    input.setVisible(false)
    runMain()
    assertEquals(listOf("suspended @1000"), sink.log.drop(2))
    assertEquals(1, system.closed)
    assertNull(system.added)
    input.setVisible(true)
    assertEquals(listOf("ready", "connected 7:0"), sink.log.drop(3))
    assertEquals(2, system.opens)
  }

  @Test fun nothingIsTouchedWhileNobodyListensOrTheAppIsHidden() {
    system.connected = listOf(keys)
    input.setVisible(true)
    input.setVisible(false)
    input.onListen(null, sink)
    assertEquals(0, system.opens)
    assertEquals(listOf("suspended @1000"), sink.log)
    input.setVisible(true)
    assertEquals(1, system.opens)
  }

  @Test fun cancelClosesAndSaysNothingMore() {
    start()
    play(0x90, 60, 80)
    input.onCancel(null)
    runMain()
    input.setVisible(false)
    assertEquals(1, system.closed)
    assertEquals(2, sink.log.size)
  }

  @Test fun listeningAgainWithoutCancelClosesTheOldDevices() {
    start()
    val second = Sink()
    input.onListen(null, second)
    assertEquals(1, system.closed)
    assertEquals(listOf("ready", "connected 7:0"), second.log)
  }

  @Test fun deviceThatOpensTooLateIsClosedAtOnce() {
    system.openResult = null
    start()
    system.removed!!(7)
    system.waiting.single()(AutoCloseable { system.closed++ })
    assertEquals(1, system.closed)
    assertEquals("lost 7:0 @1000", sink.log.last())
  }

  @Test fun deviceThatCannotBeOpenedIsLostAndMayComeBack() {
    system.openResult = { null }
    start()
    assertEquals(listOf("ready", "connected 7:0"), sink.log)
    runLater()
    assertEquals(2, system.opens)
    assertEquals(listOf("ready", "connected 7:0", "lost 7:0 @1000"), sink.log)
    system.failOpen = true
    system.added!!(keys)
    runLater()
    assertEquals("lost 7:0 @1000", sink.log.last())
    system.failOpen = false
    system.openResult = { AutoCloseable { throw java.io.IOException("gone") } }
    system.added!!(keys)
    system.removed!!(7) // A failing close is no crash.
    assertEquals("lost 7:0 @1000", sink.log.last())
  }

  @Test fun aRefusalThatPassesIsNeverSeenAndNoTryFollowsTheEnd() {
    system.openResult = { null }
    start()
    system.openResult = { AutoCloseable { system.closed++ } }
    runLater()
    play(0x90, 60, 80)
    runMain()
    assertEquals(listOf("ready", "connected 7:0", "bytes 7:0 90 3c 50 @1000"), sink.log)
    system.openResult = { null }
    system.added!!(MidiDeviceEntry(8, "Keys", listOf(0)))
    input.setVisible(false)
    runLater()
    assertEquals(3, system.opens)
  }

  private class FakeLink : BluetoothLink {
    val asked = mutableListOf<String>()
    override fun paired() = setOf("AA")
    override fun open(address: String, opened: (AutoCloseable?) -> Unit) { asked += address }
    var connected = true
    override fun isConnected(address: String) = connected
  }

  private val radioKeys = MidiDeviceEntry(9, "Radio", listOf(0), bluetoothAddress = "AA")

  @Test fun bluetoothIsReadOnlyWhenDartAsksForIt() {
    system.connected = listOf(keys, radioKeys)
    val link = FakeLink()
    val input = MidiInput(system, { _, _ -> }, { nowNs }, BluetoothKeyboards(link) { _, _ -> })
    input.setVisible(true)
    input.onListen(null, sink)
    input.onListen(mapOf("bluetooth" to false), sink)
    assertEquals(listOf("ready", "connected 7:0", "ready", "connected 7:0"), sink.log)
    assertEquals(emptyList<String>(), link.asked)
    input.onListen(mapOf("bluetooth" to true), sink)
    assertEquals(listOf("ready", "connected 7:0", "connected 9:0 bluetooth"), sink.log.drop(4))
    assertEquals(listOf("AA"), link.asked)
  }

  @Test fun aListedBluetoothKeyboardIsReportedOnlyOnceItIsConnected() {
    val waits = mutableListOf<() -> Unit>()
    val link = FakeLink().apply { connected = false }
    val input = MidiInput(system, { _, work -> waits += work }, { nowNs }, BluetoothKeyboards(link) { _, _ -> })
    fun pass() = waits.toList().also { waits.clear() }.forEach { it() }
    input.setVisible(true)
    input.onListen(mapOf("bluetooth" to true), sink)
    system.added!!(radioKeys)
    pass()
    system.removed!!(9)
    pass()
    assertEquals(listOf("ready"), sink.log)
    assertEquals(0, waits.size)
    assertEquals(0, system.opens)
    system.added!!(radioKeys)
    link.connected = true
    pass()
    assertEquals(listOf("ready", "connected 9:0 bluetooth"), sink.log)
    assertEquals(1, system.opens)
  }

  @Test fun aLostBluetoothKeyboardIsReportedAndAskedForAgainWhileVisible() {
    val waits = mutableListOf<Pair<Long, () -> Unit>>()
    val link = FakeLink()
    val input = MidiInput(system, { _, _ -> }, { nowNs }, BluetoothKeyboards(link) { ms, work -> waits += ms to work })
    input.setVisible(true)
    input.onListen(mapOf("bluetooth" to true), sink)
    system.added!!(radioKeys)
    system.removed!!(9)
    assertEquals(listOf("ready", "connected 9:0 bluetooth", "lost 9:0 @1000"), sink.log)
    waits.single { it.first == BluetoothKeyboards.RETRY_MS }.second()
    assertEquals(2, link.asked.size)
    waits.clear()
    system.added!!(radioKeys)
    system.removed!!(9)
    input.setVisible(false)
    waits.single { it.first == BluetoothKeyboards.RETRY_MS }.second()
    assertEquals(2, link.asked.size)
    input.setVisible(true)
    assertEquals(3, link.asked.size)
  }

  @Test fun aBrokenLinkEndsTheKeyboardAlsoWhenAndroidSaysNothing() {
    val waits = mutableListOf<() -> Unit>()
    val retries = mutableListOf<Pair<Long, () -> Unit>>()
    val link = FakeLink()
    val input = MidiInput(system, { _, w -> waits += w }, { nowNs }, BluetoothKeyboards(link) { ms, w -> retries += ms to w })
    fun pass() = waits.toList().also { waits.clear() }.forEach { it() }
    input.setVisible(true)
    input.onListen(mapOf("bluetooth" to true), sink)
    system.added!!(radioKeys)
    pass()
    assertEquals(listOf("ready", "connected 9:0 bluetooth"), sink.log)
    link.connected = false
    pass()
    assertEquals("lost 9:0 @1000", sink.log.last())
    retries.single { it.first == BluetoothKeyboards.RETRY_MS }.second()
    assertEquals(2, link.asked.size)
    // The late word about the old device leaves the new try alone.
    retries.clear()
    system.removed!!(9)
    assertEquals(0, retries.size)
    system.added!!(radioKeys)
    link.connected = true
    pass()
    assertEquals(listOf("lost 9:0 @1000", "connected 9:0 bluetooth"), sink.log.drop(2))
    // Listed and gone again before it connected: asked for again soon, not after the long limit.
    link.connected = false
    system.removed!!(9)
    retries.single { it.first == BluetoothKeyboards.RETRY_MS }.second()
    assertEquals(3, link.asked.size)
    retries.clear()
    system.added!!(radioKeys)
    system.removed!!(9)
    retries.single { it.first == BluetoothKeyboards.RETRY_MS }.second()
    assertEquals(4, link.asked.size)
    // The same listed device under a later attempt: when it goes, it is asked for again too.
    retries.clear()
    system.added!!(radioKeys)
    link.connected = true
    pass()
    link.connected = false
    pass()
    retries.single { it.first == BluetoothKeyboards.RETRY_MS }.second()
    link.connected = true
    pass()
    retries.clear()
    system.removed!!(9)
    retries.single { it.first == BluetoothKeyboards.RETRY_MS }.second()
    assertEquals(6, link.asked.size)
    input.setVisible(false)
    pass()
    assertEquals(0, waits.size)
  }

  @Test fun noMidiAndARefusingSystemAreErrorsNotCrashes() {
    system.available = false
    start()
    input.setVisible(false)
    input.setVisible(true)
    assertEquals(listOf("error midi_unavailable"), sink.log)
    system.available = true
    system.failWatch = true
    input.onListen(null, sink)
    assertEquals(listOf("ready", "error midi_unavailable"), sink.log.drop(1))
    assertEquals(0, system.opens)
  }
}
