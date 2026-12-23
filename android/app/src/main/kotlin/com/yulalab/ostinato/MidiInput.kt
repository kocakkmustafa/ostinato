package com.yulalab.ostinato

import android.media.midi.MidiDeviceInfo
import io.flutter.plugin.common.EventChannel

/**
 * How a keyboard is shown; empty when it says nothing about itself. [model] is null when it gives a
 * name. Otherwise it says which model it is, and is empty when only the maker or nothing is known.
 */
data class KeyboardName(val shown: String, val model: String?)

/** [property] reads one of MidiDeviceInfo's properties. */
fun keyboardName(property: (String) -> String?): KeyboardName {
  fun read(key: String) = property(key)?.takeIf { it.isNotBlank() }
  read(MidiDeviceInfo.PROPERTY_NAME)?.let { return KeyboardName(it, null) }
  val maker = read(MidiDeviceInfo.PROPERTY_MANUFACTURER)
  val product = read(MidiDeviceInfo.PROPERTY_PRODUCT) ?: return KeyboardName(maker.orEmpty(), "")
  return KeyboardName(product, listOfNotNull(maker, product).joinToString("/"))
}

/** One connected keyboard and its outputs (the ports the phone reads from). */
data class MidiDeviceEntry(
  val id: Int,
  val name: String,
  val outputs: List<Int>,
  /** Null for a cable; empty when the system does not tell the address. */
  val bluetoothAddress: String? = null,
  /** [KeyboardName.model] */
  val model: String? = null,
)

/** The part of Android's MIDI system [MidiInput] needs. Callbacks except [Listener] come on the main thread. */
interface MidiSystem {
  /** Called on the system's own thread. [timeNs] is on the System.nanoTime clock, 0 when unknown. */
  fun interface Listener {
    fun onBytes(output: Int, bytes: ByteArray, timeNs: Long)
  }

  fun isAvailable(): Boolean
  fun watch(added: (MidiDeviceEntry) -> Unit, removed: (Int) -> Unit)
  fun unwatch()
  fun devices(): List<MidiDeviceEntry>

  /** [opened] gets what closes the device again, or null when it could not be opened. */
  fun open(device: MidiDeviceEntry, listener: Listener, opened: (AutoCloseable?) -> Unit)
}

/**
 * O2-161: the Android half of `lib/app/midi/`. It works only while Dart listens AND the activity is
 * visible; otherwise no device is open. It gives no meaning to the bytes; Dart releases held notes
 * when a source is lost or the input is suspended. Main thread only, except the byte callback.
 */
class MidiInput(
  private val system: MidiSystem,
  /** Runs the work on the main thread, in order, after so many milliseconds. */
  private val onMain: (Long, () -> Unit) -> Unit,
  private val nowNs: () -> Long = System::nanoTime,
  /** Used only while Dart listens with Bluetooth switched on (O2-162). */
  private val keyboards: BluetoothKeyboards? = null,
) : EventChannel.StreamHandler {
  private class Open(val entry: MidiDeviceEntry, /** Over Bluetooth: the attempt it belongs to. */ var attempt: Any?) {
    var handle: AutoCloseable? = null
    var live = true
    var announced = false
    val lastSentUs = HashMap<Int, Long>()
    fun sourceId(output: Int) = "${entry.id}:$output"
  }

  private var sink: EventChannel.EventSink? = null
  private var bluetooth = false
  private var visible = false
  private var running = false
  private val open = LinkedHashMap<Int, Open>()

  override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
    end()
    sink = events
    bluetooth = (arguments as? Map<*, *>)?.get("bluetooth") == true
    if (!system.isAvailable()) {
      fail("no MIDI on this device")
      return
    }
    if (visible) begin() else send("suspended", "timeUs" to nowUs())
  }

  override fun onCancel(arguments: Any?) = detach()

  /** From onStart and onStop. */
  fun setVisible(value: Boolean) {
    if (visible == value) return
    visible = value
    if (sink == null) return
    if (value) {
      if (system.isAvailable()) begin()
    } else if (running) {
      end()
      send("suspended", "timeUs" to nowUs())
    }
  }

  /** The engine goes away or Dart stopped listening. */
  fun detach() {
    end()
    sink = null
  }

  private fun begin() {
    running = true
    send("ready")
    try {
      // Watch first: a keyboard plugged in between is then announced twice, not missed.
      system.watch(::add, ::remove)
      if (bluetooth) keyboards?.start()
      system.devices().forEach(::add)
    } catch (e: RuntimeException) {
      end()
      fail(e.javaClass.simpleName)
    }
  }

  private fun end() {
    if (!running) return
    running = false
    quietly { system.unwatch() }
    open.values.forEach(::close)
    open.clear()
    keyboards?.stop()
  }

  private fun add(entry: MidiDeviceEntry) {
    if (!running || entry.outputs.isEmpty() || open.containsKey(entry.id)) return
    if (entry.bluetoothAddress != null) {
      if (!bluetooth) return
    }
    val item = Open(entry, entry.bluetoothAddress?.let { keyboards?.attempt(it) })
    open[entry.id] = item
    announce(item)
  }

  /** Android lists a Bluetooth keyboard before it is connected, also one that is switched off. */
  private fun announce(item: Open) {
    val address = item.entry.bluetoothAddress
    if (address != null && keyboards != null) {
      if (!keyboards.isConnected(address)) {
        onMain(LINK_MS) { if (item.live) announce(item) }
        return
      }
      keyboards.appeared(address)
      item.attempt = keyboards.attempt(address)
    }
    item.announced = true
    val listener = MidiSystem.Listener { output, bytes, timeNs ->
      val now = nowNs()
      val atUs = (if (timeNs in 1..now) timeNs else now) / 1000
      onMain(0) { if (item.live) receive(item, output, bytes, atUs) }
    }
    // Announced before opening, so that the first bytes already have an owner.
    val model = listOfNotNull(item.entry.model?.let { "model" to it }).toTypedArray()
    item.entry.outputs.forEach {
      send(
        "connected",
        "id" to item.sourceId(it),
        "name" to item.entry.name,
        "bluetooth" to (address != null),
        *model,
      )
    }
    openDevice(item, listener, lastTry = false)
    if (address != null) watchLink(item, address)
  }

  /**
   * Android need not say that the radio link broke, for example when Bluetooth is switched off. The
   * held keys must end then too. A device that is still listed waits for its link as at the start.
   */
  private fun watchLink(item: Open, address: String) {
    onMain(LINK_MS) {
      when {
        !item.live -> Unit
        keyboards?.isConnected(address) != false -> watchLink(item, address)
        else -> {
          remove(item.entry.id)
          add(item.entry)
        }
      }
    }
  }

  private fun openDevice(item: Open, listener: MidiSystem.Listener, lastTry: Boolean) {
    // A refusal may pass, for example right after the app returns: one more try, then it is lost.
    val refused = {
      when {
        !item.live -> Unit
        lastTry -> remove(item.entry.id)
        else -> onMain(RETRY_MS) { if (item.live) openDevice(item, listener, lastTry = true) }
      }
    }
    try {
      system.open(item.entry, listener) { handle ->
        when {
          handle == null -> refused()
          item.live -> item.handle = handle
          else -> quietly { handle.close() } // Pulled or stopped while it was opening.
        }
      }
    } catch (e: RuntimeException) {
      refused()
    }
  }

  private fun receive(item: Open, output: Int, bytes: ByteArray, atUs: Long) {
    // Timing clock says nothing about keys and may come 50 times a second. A few are enough to show
    // that the keyboard is alive.
    val last = item.lastSentUs[output]
    if (last != null && atUs - last < CLOCK_EVERY_US && bytes.all { it == TIMING_CLOCK }) return
    item.lastSentUs[output] = atUs
    send("bytes", "id" to item.sourceId(output), "timeUs" to atUs, "bytes" to bytes)
  }

  private fun remove(id: Int) {
    val item = open.remove(id) ?: return
    close(item)
    if (item.announced) {
      item.entry.outputs.forEach { send("lost", "id" to item.sourceId(it), "timeUs" to nowUs()) }
    }
    // The late word about an older device must not end a newer attempt.
    val address = item.entry.bluetoothAddress ?: return
    if (keyboards?.attempt(address) === item.attempt) keyboards?.lost(address)
  }

  private fun close(item: Open) {
    item.live = false
    item.handle?.let { quietly { it.close() } }
    item.handle = null
  }

  private fun nowUs() = nowNs() / 1000

  private fun send(type: String, vararg fields: Pair<String, Any>) {
    sink?.success(mapOf("type" to type, *fields))
  }

  private fun fail(reason: String) {
    sink?.error("midi_unavailable", reason, null)
  }

  /** A device that is already gone may refuse to close. */
  private fun quietly(block: () -> Unit) {
    try {
      block()
    } catch (_: Exception) {
    }
  }

  companion object {
    const val CHANNEL = "com.yulalab.ostinato/midi_input"
    private const val TIMING_CLOCK = 0xF8.toByte()
    private const val CLOCK_EVERY_US = 250_000L
    private const val RETRY_MS = 500L
    private const val LINK_MS = 1_000L
  }
}
