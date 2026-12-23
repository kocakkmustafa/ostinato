package com.yulalab.ostinato

/** The part of Android [BluetoothKeyboards] needs. Main thread only. */
interface BluetoothLink {
  /** The addresses of the keyboards the person has chosen for this app. */
  fun paired(): Set<String>

  /** [opened] gets what ends the connection again, or null when it could not be made. It may never come. */
  fun open(address: String, opened: (AutoCloseable?) -> Unit)

  /** Whether the radio connection stands. */
  fun isConnected(address: String): Boolean
}

/**
 * O2-162: keeps the chosen Bluetooth keyboards connected while [MidiInput] works. Android connects a
 * keyboard only for an app that asks, and lets it go when that app closes it. The keyboard then shows
 * up among the devices of [MidiSystem] like one on a cable, and its notes come from there. Android
 * lists it before the radio connection stands, so [MidiInput] waits for [isConnected].
 *
 * A keyboard that is lost, does not answer or does not connect is asked for again until [stop].
 */
class BluetoothKeyboards(
  private val link: BluetoothLink,
  /** Runs the work on the main thread after so many milliseconds. */
  private val onMain: (Long, () -> Unit) -> Unit,
) {
  private class Attempt {
    var handle: AutoCloseable? = null
    var live = true
    var appeared = false
  }

  private var running = false
  private val attempts = LinkedHashMap<String, Attempt>()

  fun start() {
    running = true
    link.paired().forEach(::connect)
  }

  fun stop() {
    running = false
    attempts.keys.toList().forEach(::drop)
  }

  /** The person has just chosen it: a try that has not succeeded so far starts anew. */
  fun chosen(address: String) {
    if (attempts[address]?.appeared == true) return
    drop(address)
    connect(address)
  }

  fun forgetAll() = attempts.keys.toList().forEach(::drop)

  fun isConnected(address: String) = link.isConnected(address)

  /** What stands for the running attempt, to tell it from a later one. */
  fun attempt(address: String): Any? = attempts[address]

  /** It is listed and [isConnected]. */
  fun appeared(address: String) {
    attempts[address]?.appeared = true
  }

  fun lost(address: String) {
    if (drop(address)) again(address)
  }

  private fun connect(address: String) {
    if (!running || attempts.containsKey(address)) return
    val attempt = Attempt()
    attempts[address] = attempt
    onMain(APPEAR_MS) { if (attempt.live && !attempt.appeared) lost(address) }
    val opened = { handle: AutoCloseable? ->
      when {
        !attempt.live -> close(handle) // Stopped or tried again in the meantime.
        handle == null -> lost(address)
        else -> attempt.handle = handle
      }
    }
    try {
      link.open(address, opened)
    } catch (e: RuntimeException) {
      opened(null)
    }
  }

  private fun again(address: String) = onMain(RETRY_MS) { if (address in link.paired()) connect(address) }

  private fun drop(address: String): Boolean {
    val attempt = attempts.remove(address) ?: return false
    attempt.live = false
    close(attempt.handle)
    return true
  }

  /** A connection that is already gone may refuse to close. */
  private fun close(handle: AutoCloseable?) {
    try {
      handle?.close()
    } catch (_: Exception) {
    }
  }

  companion object {
    const val RETRY_MS = 5_000L
    const val APPEAR_MS = 30_000L
  }
}
