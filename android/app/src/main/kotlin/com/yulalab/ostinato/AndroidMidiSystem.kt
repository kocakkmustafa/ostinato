package com.yulalab.ostinato

import android.bluetooth.BluetoothDevice
import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.media.midi.MidiDevice
import android.media.midi.MidiDeviceInfo
import android.media.midi.MidiManager
import android.media.midi.MidiReceiver
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

/**
 * O2-161: [MidiSystem] over android.media.midi. Needs no permission and no manifest entry; without
 * the MIDI feature the phone simply has no keyboard input. Bluetooth keyboards are listed too;
 * [MidiInput] reads them only when Dart asks for it (O2-162). Devices that other apps offer are read
 * in debug builds only (the virtual keyboard).
 */
class AndroidMidiSystem(context: Context, private val main: Handler) : MidiSystem {
  /** Asked for only when Dart listens. */
  private val manager: MidiManager? by lazy {
    if (context.packageManager.hasSystemFeature(PackageManager.FEATURE_MIDI)) {
      context.getSystemService(Context.MIDI_SERVICE) as? MidiManager
    } else {
      null
    }
  }
  private val types: Set<Int> =
    if (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0) {
      setOf(MidiDeviceInfo.TYPE_USB, MidiDeviceInfo.TYPE_BLUETOOTH, MidiDeviceInfo.TYPE_VIRTUAL)
    } else {
      setOf(MidiDeviceInfo.TYPE_USB, MidiDeviceInfo.TYPE_BLUETOOTH)
    }
  private var callback: MidiManager.DeviceCallback? = null

  override fun isAvailable() = manager != null

  override fun watch(added: (MidiDeviceEntry) -> Unit, removed: (Int) -> Unit) {
    val watcher = object : MidiManager.DeviceCallback() {
      override fun onDeviceAdded(device: MidiDeviceInfo) {
        if (callback === this && device.type in types) added(entry(device))
      }

      override fun onDeviceRemoved(device: MidiDeviceInfo) {
        if (callback === this) removed(device.id)
      }
    }
    callback = watcher
    if (Build.VERSION.SDK_INT >= 33) {
      manager?.registerDeviceCallback(MidiManager.TRANSPORT_MIDI_BYTE_STREAM, main::post, watcher)
    } else {
      @Suppress("DEPRECATION")
      manager?.registerDeviceCallback(watcher, main)
    }
  }

  override fun unwatch() {
    val watcher = callback ?: return
    callback = null
    manager?.unregisterDeviceCallback(watcher)
  }

  override fun devices(): List<MidiDeviceEntry> = infos().filter { it.type in types }.map(::entry)

  override fun open(
    device: MidiDeviceEntry,
    listener: MidiSystem.Listener,
    opened: (AutoCloseable?) -> Unit,
  ) {
    val info = infos().firstOrNull { it.id == device.id }
    val midiManager = manager
    if (midiManager == null || info == null) {
      opened(null)
      return
    }
    midiManager.openDevice(info, { midi: MidiDevice? -> opened(midi?.let { connect(it, device, listener) }) }, main)
  }

  /** Null when no output could be opened. */
  private fun connect(midi: MidiDevice, device: MidiDeviceEntry, listener: MidiSystem.Listener): AutoCloseable? {
    val ports = device.outputs.mapNotNull { number ->
      midi.openOutputPort(number)?.also { port ->
        port.connect(object : MidiReceiver() {
          override fun onSend(msg: ByteArray, offset: Int, count: Int, timestamp: Long) {
            listener.onBytes(number, msg.copyOfRange(offset, offset + count), timestamp)
          }
        })
      }
    }
    if (ports.isEmpty()) {
      midi.close()
      return null
    }
    return AutoCloseable {
      try {
        ports.forEach { it.close() }
      } finally {
        midi.close()
      }
    }
  }

  private fun infos(): List<MidiDeviceInfo> {
    val midiManager = manager ?: return emptyList()
    if (Build.VERSION.SDK_INT >= 33) {
      return midiManager.getDevicesForTransport(MidiManager.TRANSPORT_MIDI_BYTE_STREAM).toList()
    }
    @Suppress("DEPRECATION")
    return midiManager.devices.toList()
  }

  private fun entry(info: MidiDeviceInfo): MidiDeviceEntry {
    val name = keyboardName { info.properties.getString(it) }
    return MidiDeviceEntry(
      id = info.id,
      name = name.shown,
      outputs = info.ports.filter { it.type == MidiDeviceInfo.PortInfo.TYPE_OUTPUT }.map { it.portNumber },
      bluetoothAddress = if (info.type == MidiDeviceInfo.TYPE_BLUETOOTH) address(info) else null,
      model = name.model,
    )
  }

  private fun address(info: MidiDeviceInfo): String {
    @Suppress("DEPRECATION")
    val device = info.properties.getParcelable<BluetoothDevice>(MidiDeviceInfo.PROPERTY_BLUETOOTH_DEVICE)
    return device?.address?.uppercase().orEmpty()
  }

  companion object {
    fun register(engine: FlutterEngine, context: Context, keyboards: BluetoothKeyboards): MidiInput {
      val main = Handler(Looper.getMainLooper())
      val input = MidiInput(
        AndroidMidiSystem(context, main),
        { delayMs, work -> main.postDelayed(work, delayMs) },
        keyboards = keyboards,
      )
      EventChannel(engine.dartExecutor.binaryMessenger, MidiInput.CHANNEL).setStreamHandler(input)
      return input
    }
  }
}
