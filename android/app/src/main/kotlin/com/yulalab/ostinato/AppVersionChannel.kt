package com.yulalab.ostinato

import android.content.Context
import android.os.Build
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * O2-116: the version and build number of the INSTALLED package, for one line in
 * Settings. Stores nothing, sends nothing, asks for no permission.
 */
object AppVersionChannel {
  const val NAME = "com.yulalab.ostinato/app_version"

  fun register(engine: FlutterEngine, context: Context) {
    val app = context.applicationContext
    MethodChannel(engine.dartExecutor.binaryMessenger, NAME).setMethodCallHandler { call, result ->
      if (call.method == "read") result.success(read(app)) else result.notImplemented()
    }
  }

  /** Null when the system does not name this package; Dart then shows no line. */
  fun read(context: Context): Map<String, String>? = try {
    val info = context.packageManager.getPackageInfo(context.packageName, 0)
    @Suppress("DEPRECATION")
    val build = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
    info.versionName?.let { mapOf("version" to it, "build" to build.toString()) }
  } catch (_: Exception) {
    null
  }
}
