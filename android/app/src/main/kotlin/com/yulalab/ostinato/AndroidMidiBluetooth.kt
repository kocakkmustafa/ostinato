package com.yulalab.ostinato

import android.Manifest
import android.app.Activity
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.companion.AssociationInfo
import android.companion.AssociationRequest
import android.companion.BluetoothLeDeviceFilter
import android.companion.CompanionDeviceManager
import android.content.Context
import android.content.Intent
import android.content.IntentSender
import android.content.pm.PackageManager
import android.media.midi.MidiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import androidx.annotation.RequiresApi
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * O2-162: the Android half of `lib/app/midi/midi_bluetooth_port.dart`. The search and the list are the
 * system's own (CompanionDeviceManager), so the app needs neither the location nor the right to search;
 * only "connect to nearby devices" from Android 12 on. Which keyboards were chosen is kept by the
 * system, not by the app. Its permissions stand in src/bluetoothMidi/AndroidManifest.xml.
 */
class AndroidMidiBluetooth(
  private val activity: Activity,
  private val main: Handler,
) : MethodChannel.MethodCallHandler, BluetoothLink {
  val keyboards = BluetoothKeyboards(this) { delayMs, work -> main.postDelayed(work, delayMs) }

  /** The answer to "choose". Another one, or null, means the list is no longer wanted. */
  private var choosing: MethodChannel.Result? = null

  /** A keyboard may use a private address that only the device object from the list can reach. */
  private val found = HashMap<String, BluetoothDevice>()

  override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
    try {
      when (call.method) {
        "requestAccess" -> result.success(access())
        "choose" -> choose(result)
        "cancelChoose" -> {
          if (choosing != null) activity.finishActivity(REQUEST)
          answer(false)
          result.success(null)
        }
        "pairedCount" -> result.success(paired().size)
        "forgetPaired" -> {
          forget()
          result.success(null)
        }
        else -> result.notImplemented()
      }
    } catch (e: RuntimeException) {
      if (call.method == "choose") answer(false) else result.error("midi_bluetooth", e.javaClass.simpleName, null)
    }
  }

  private fun access(): String {
    val features = activity.packageManager
    val adapter = adapter()
    return when {
      Build.VERSION.SDK_INT < 26 || adapter == null ||
        !features.hasSystemFeature(PackageManager.FEATURE_MIDI) ||
        !features.hasSystemFeature(PackageManager.FEATURE_BLUETOOTH_LE) ||
        !features.hasSystemFeature(PackageManager.FEATURE_COMPANION_DEVICE_SETUP) -> "unsupported"
      !mayConnect() -> "needsPermission"
      !adapter.isEnabled -> "off"
      else -> "ready"
    }
  }

  private fun mayConnect() = Build.VERSION.SDK_INT < 31 ||
    activity.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED

  private fun bluetooth() = activity.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager

  private fun adapter() = bluetooth()?.adapter

  // Choosing

  private fun choose(result: MethodChannel.Result) {
    answer(false)
    choosing = result
    if (Build.VERSION.SDK_INT < 26) return answer(false)
    val request = AssociationRequest.Builder()
      .addDeviceFilter(
        BluetoothLeDeviceFilter.Builder()
          .setScanFilter(ScanFilter.Builder().setServiceUuid(ParcelUuid.fromString(MIDI_SERVICE)).build())
          .build(),
      )
      .build()
    var listed = false
    // Before Android 13 the system ends a search without any keyboard after 20 s and tells nobody.
    main.postDelayed({ if (choosing === result && !listed) answer(false) }, SEARCH_MS)
    companion()!!.associate(request, object : CompanionDeviceManager.Callback() {
      // From Android 13 on the system calls onAssociationPending, which by default comes here too.
      @Deprecated("Deprecated in Java")
      override fun onDeviceFound(list: IntentSender) {
        if (choosing !== result) return
        listed = true
        try {
          activity.startIntentSenderForResult(list, REQUEST, null, 0, 0, 0)
        } catch (e: IntentSender.SendIntentException) {
          answer(false)
        }
      }

      override fun onFailure(error: CharSequence?) {
        if (choosing === result) answer(false)
      }
    }, main)
  }

  /** True when the result belongs to the list opened here. */
  fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
    if (requestCode != REQUEST) return false
    val address = if (resultCode == Activity.RESULT_OK && Build.VERSION.SDK_INT >= 26) chosen(data) else null
    if (address != null) keyboards.chosen(address)
    answer(address != null)
    return true
  }

  @RequiresApi(26)
  private fun chosen(data: Intent?): String? {
    @Suppress("DEPRECATION")
    val picked = data?.getParcelableExtra<android.os.Parcelable>(CompanionDeviceManager.EXTRA_DEVICE)
    var device = (picked as? ScanResult)?.device ?: picked as? BluetoothDevice
    if (device == null && Build.VERSION.SDK_INT >= 33) {
      val association =
        data?.getParcelableExtra(CompanionDeviceManager.EXTRA_ASSOCIATION, AssociationInfo::class.java)
      if (Build.VERSION.SDK_INT >= 34) {
        device = association?.associatedDevice?.let { it.bleDevice?.device ?: it.bluetoothDevice }
      }
      if (device == null) return association?.deviceMacAddress?.toString()?.uppercase()
    }
    return device?.let { it.address.uppercase().also { address -> found[address] = it } }
  }

  private fun answer(chosen: Boolean) {
    val result = choosing
    choosing = null
    result?.success(chosen)
  }

  // Connecting

  @Suppress("DEPRECATION")
  override fun paired(): Set<String> = try {
    when {
      Build.VERSION.SDK_INT >= 33 ->
        companion()?.myAssociations.orEmpty().mapNotNull { it.deviceMacAddress?.toString() }
      Build.VERSION.SDK_INT >= 26 -> companion()?.associations.orEmpty()
      else -> emptyList()
    }.mapTo(LinkedHashSet()) { it.uppercase() }
  } catch (_: RuntimeException) {
    emptySet()
  }

  override fun open(address: String, opened: (AutoCloseable?) -> Unit) {
    val midi = activity.getSystemService(Context.MIDI_SERVICE) as? MidiManager
    // With Bluetooth off the system's MIDI service would work on a connection that is null. The next try
    // looks again.
    if (midi == null || !mayConnect() || adapter()?.isEnabled != true) return opened(null)
    val device = found[address] ?: adapter()?.getRemoteDevice(address) ?: return opened(null)
    // The device must stay referenced: when it is closed or collected, the keyboard goes for everyone.
    midi.openBluetoothDevice(device, { opened(it) }, main)
  }

  /** Without an address nothing can be asked; then the system's list has to do. */
  override fun isConnected(address: String) = address.isEmpty() || try {
    val device = found[address] ?: adapter()?.getRemoteDevice(address)
    device != null &&
      bluetooth()?.getConnectionState(device, BluetoothProfile.GATT) == BluetoothProfile.STATE_CONNECTED
  } catch (_: RuntimeException) {
    false
  }

  private fun forget() {
    keyboards.forgetAll()
    found.clear()
    val manager = companion() ?: return
    if (Build.VERSION.SDK_INT >= 33) {
      manager.myAssociations.forEach { manager.disassociate(it.id) }
    } else if (Build.VERSION.SDK_INT >= 26) {
      @Suppress("DEPRECATION")
      manager.associations.forEach { manager.disassociate(it) }
    }
  }

  private fun companion(): CompanionDeviceManager? =
    if (Build.VERSION.SDK_INT >= 26 &&
      activity.packageManager.hasSystemFeature(PackageManager.FEATURE_COMPANION_DEVICE_SETUP)
    ) {
      activity.getSystemService(CompanionDeviceManager::class.java)
    } else {
      null
    }

  /** The engine goes away. */
  fun detach() {
    keyboards.stop()
    answer(false)
  }

  companion object {
    private const val CHANNEL = "com.yulalab.ostinato/midi_bluetooth"

    /** MIDI over Bluetooth Low Energy: the service every such keyboard offers. */
    private const val MIDI_SERVICE = "03b80e5a-ede8-4b33-a751-6ce34ec4c700"
    private const val REQUEST = 162
    private const val SEARCH_MS = 25_000L

    fun register(engine: FlutterEngine, activity: Activity): AndroidMidiBluetooth {
      val bluetooth = AndroidMidiBluetooth(activity, Handler(Looper.getMainLooper()))
      MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler(bluetooth)
      return bluetooth
    }
  }
}
