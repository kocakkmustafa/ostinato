package com.yulalab.ostinato

import android.app.Activity
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * OST-203: sign-in, account and parental-consent screens ask the platform to
 * hide their content while they are visible. Dart sends a COUNTED flag, so
 * `setActive(true)` arrives on the 0→1 transition and `setActive(false)` on 1→0.
 *
 * - API 33+: only the recents ("app switcher") snapshot is hidden
 *   ([Activity.setRecentsScreenshotEnabled]); the user's own screenshots are not
 *   blocked.
 * - API < 33: FLAG_SECURE on the window. On these versions it also blocks the
 *   user's screenshots, but only while those screens are open.
 *
 * Reads nothing, stores nothing, asks for no permission.
 */
object SensitiveScreenChannel {
  const val NAME = "ostinato/sensitive_screen"

  fun register(engine: FlutterEngine, activity: Activity) {
    MethodChannel(engine.dartExecutor.binaryMessenger, NAME).setMethodCallHandler { call, result ->
      if (call.method != "setActive") {
        result.notImplemented()
        return@setMethodCallHandler
      }
      val active = call.arguments as? Boolean
      if (active == null) {
        result.error("bad_args", "setActive expects a bool", null)
        return@setMethodCallHandler
      }
      apply(activity, active)
      result.success(null)
    }
  }

  fun apply(activity: Activity, active: Boolean) {
    if (Build.VERSION.SDK_INT >= 33) {
      activity.setRecentsScreenshotEnabled(!active)
    } else if (active) {
      secureSetByUs = true
      activity.window.setFlags(
        WindowManager.LayoutParams.FLAG_SECURE,
        WindowManager.LayoutParams.FLAG_SECURE,
      )
    } else if (secureSetByUs) {
      // Clear only a flag this channel set; never override another owner's.
      secureSetByUs = false
      activity.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }
  }

  /** Called when the engine goes away so a dead handler cannot hold the Activity. */
  fun unregister(engine: FlutterEngine) {
    MethodChannel(engine.dartExecutor.binaryMessenger, NAME).setMethodCallHandler(null)
  }

  // Main thread only (channel handler and Activity callbacks).
  private var secureSetByUs = false
}
