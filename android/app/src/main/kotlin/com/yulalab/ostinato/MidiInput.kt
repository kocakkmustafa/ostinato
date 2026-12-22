package com.yulalab.ostinato

import io.flutter.plugin.common.EventChannel

/** One connected keyboard and its outputs (the ports the phone reads from). */
data class MidiDeviceEntry(val id: Int, val name: String, val outputs: List<Int>)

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
  private val onMain: (() -> Unit) -> Unit,
  private val nowNs: () -> Long = System::nanoTime,
) : EventChannel.StreamHandler {
  private class Open(val entry: MidiDeviceEntry) {
    var handle: AutoCloseable? = null
    var live = true
    fun sourceId(output: Int) = "${entry.id}:$output"
  }

  private var sink: EventChannel.EventSink? = null
  private var visible = false
  private var running = false
  private val open = LinkedHashMap<Int, Open>()

  override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
    end()
    sink = events
    if (!system.isAvailable()) {
      fail("no MIDI on this device")
      return
    }
    if (visible) begin()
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
  }

  private fun add(entry: MidiDeviceEntry) {
    if (!running || entry.outputs.isEmpty() || open.containsKey(entry.id)) return
    val item = Open(entry)
    open[entry.id] = item
    val listener = MidiSystem.Listener { output, bytes, timeNs ->
      // Timing clock runs all the time on some keyboards and says nothing about keys.
      if (bytes.any { it != TIMING_CLOCK }) {
        val now = nowNs()
        val at = if (timeNs in 1..now) timeNs else now
        onMain {
          if (item.live) {
            send("bytes", "id" to item.sourceId(output), "timeUs" to at / 1000, "bytes" to bytes)
          }
        }
      }
    }
    // Announced before opening, so that the first bytes already have an owner.
    entry.outputs.forEach { send("connected", "id" to item.sourceId(it), "name" to entry.name) }
    try {
      system.open(entry, listener) { handle ->
        when {
          handle == null -> if (item.live) remove(entry.id)
          item.live -> item.handle = handle
          else -> quietly { handle.close() } // Pulled or stopped while it was opening.
        }
      }
    } catch (e: RuntimeException) {
      if (item.live) remove(entry.id)
    }
  }

  private fun remove(id: Int) {
    val item = open.remove(id) ?: return
    close(item)
    item.entry.outputs.forEach { send("lost", "id" to item.sourceId(it), "timeUs" to nowUs()) }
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
  }
}
