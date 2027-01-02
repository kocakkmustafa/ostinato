package com.yulalab.ostinato

import android.content.Context
import android.speech.tts.TextToSpeech
import android.speech.tts.Voice
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * OS-38: says a sentence of the correction with the voice of the phone. Only
 * voices that need no network are used, so the text stays on the phone. The
 * engine is started on the first question, not with the app.
 */
class SpeechChannel(private val context: Context) : MethodChannel.MethodCallHandler {
  private var engine: TextToSpeech? = null
  private var ready: Boolean? = null
  private val waiting = mutableListOf<() -> Unit>()

  override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
    val tag = call.argument<String>("language") ?: ""
    when (call.method) {
      "isAvailable" -> whenReady { result.success(voice(tag) != null) }
      "speak" -> whenReady {
        val text = call.argument<String>("text")
        val voice = voice(tag)
        val tts = engine
        if (text == null || voice == null || tts == null) {
          result.error("no_voice", null, null)
        } else {
          tts.voice = voice
          tts.speak(text, TextToSpeech.QUEUE_FLUSH, null, "correction")
          result.success(null)
        }
      }
      "stop" -> {
        // A sentence still waiting for the engine is dropped by the caller.
        engine?.stop()
        result.success(null)
      }
      else -> result.notImplemented()
    }
  }

  private fun whenReady(action: () -> Unit) {
    if (ready != null) return action()
    waiting.add(action)
    if (engine != null) return
    engine = TextToSpeech(context) { status ->
      ready = status == TextToSpeech.SUCCESS
      val run = waiting.toList()
      waiting.clear()
      run.forEach { it() }
    }
  }

  /** The voice of exactly `tag` (`pt-BR`), else of its language. */
  private fun voice(tag: String): Voice? {
    if (ready != true) return null
    val wanted = Locale.forLanguageTag(if (tag == "zh-Hans") "zh-CN" else tag)
    val voices = try {
      engine?.voices.orEmpty().filter {
        !it.isNetworkConnectionRequired &&
          !it.features.contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED) &&
          // `id` is "in" on older systems.
          it.locale.toLanguageTag().substringBefore('-') == wanted.toLanguageTag().substringBefore('-')
      }
    } catch (_: Exception) {
      emptyList()
    }
    return voices.firstOrNull { it.locale.country == wanted.country } ?: voices.firstOrNull()
  }

  fun close() {
    engine?.shutdown()
    engine = null
    ready = null
    waiting.clear()
  }

  companion object {
    const val NAME = "com.yulalab.ostinato/speech"

    fun register(engine: FlutterEngine, context: Context): SpeechChannel {
      val speech = SpeechChannel(context.applicationContext)
      MethodChannel(engine.dartExecutor.binaryMessenger, NAME).setMethodCallHandler(speech)
      return speech
    }
  }
}
