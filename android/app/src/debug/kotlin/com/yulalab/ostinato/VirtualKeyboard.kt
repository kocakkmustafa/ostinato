package com.yulalab.ostinato

import android.app.Activity
import android.app.Application
import android.content.ComponentName
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.media.midi.MidiDeviceService
import android.media.midi.MidiReceiver
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * O2-161, DEBUG BUILDS ONLY (this source set is not in profile or release): a keyboard without
 * hardware. Android itself offers it as a MIDI device, so `MidiInput` hears it the way it hears a real
 * one. "unplug" switches the component off, and the system then removes the device like a pulled cable.
 * Used by `tool/midi_keyboard_probe.dart`.
 */
class VirtualKeyboardService : MidiDeviceService() {
  override fun onCreate() {
    super.onCreate()
    current = this
  }

  override fun onDestroy() {
    if (current === this) current = null
    super.onDestroy()
  }

  /** The app writes nothing to the keyboard. */
  override fun onGetInputPortReceivers(): Array<MidiReceiver> = emptyArray()

  companion object {
    @Volatile var current: VirtualKeyboardService? = null
  }
}

/** Starts with the process, so that the shipped code needs no line about the virtual keyboard. */
class VirtualKeyboardProvider : ContentProvider(), Application.ActivityLifecycleCallbacks {
  override fun onCreate(): Boolean {
    (context?.applicationContext as? Application)?.registerActivityLifecycleCallbacks(this)
    return true
  }

  override fun onActivityStarted(activity: Activity) {
    val engine = (activity as? FlutterActivity)?.let(::engineOf) ?: return
    val app = activity.applicationContext
    MethodChannel(engine.dartExecutor.binaryMessenger, "com.yulalab.ostinato/debug_virtual_keyboard")
      .setMethodCallHandler { call, result -> handle(app, call, result) }
  }

  /** `getFlutterEngine()` is protected; the shipped activity gets no debug opening for it. */
  private fun engineOf(activity: FlutterActivity): FlutterEngine? =
    FlutterActivity::class.java.getDeclaredMethod("getFlutterEngine")
      .apply { isAccessible = true }
      .invoke(activity) as? FlutterEngine

  private fun handle(app: Context, call: MethodCall, result: MethodChannel.Result) {
    when (call.method) {
      "plug" -> { setPlugged(app, true); result.success(null) }
      "unplug" -> { setPlugged(app, false); result.success(null) }
      // Answers with the time stamp the bytes were sent with, in microseconds.
      "send" -> {
        val port = VirtualKeyboardService.current?.outputPortReceivers?.firstOrNull()
        val bytes = call.argument<ByteArray>("bytes")
        if (port == null || bytes == null) {
          result.error("not_open", "nobody listens to the virtual keyboard", null)
          return
        }
        val timeNs = System.nanoTime()
        port.send(bytes, 0, bytes.size, timeNs)
        result.success(timeNs / 1000)
      }
      else -> result.notImplemented()
    }
  }

  private fun setPlugged(app: Context, plugged: Boolean) = app.packageManager.setComponentEnabledSetting(
    ComponentName(app, VirtualKeyboardService::class.java),
    if (plugged) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
    else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
    PackageManager.DONT_KILL_APP,
  )

  override fun onActivityCreated(activity: Activity, state: Bundle?) = Unit
  override fun onActivityResumed(activity: Activity) = Unit
  override fun onActivityPaused(activity: Activity) = Unit
  override fun onActivityStopped(activity: Activity) = Unit
  override fun onActivitySaveInstanceState(activity: Activity, state: Bundle) = Unit
  override fun onActivityDestroyed(activity: Activity) = Unit

  override fun query(u: Uri, p: Array<String>?, s: String?, a: Array<String>?, o: String?) = null
  override fun getType(uri: Uri): String? = null
  override fun insert(uri: Uri, values: ContentValues?): Uri? = null
  override fun delete(uri: Uri, s: String?, a: Array<String>?) = 0
  override fun update(uri: Uri, v: ContentValues?, s: String?, a: Array<String>?) = 0
}
