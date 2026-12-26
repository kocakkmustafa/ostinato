package com.yulalab.ostinato

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Build
import android.os.Handler
import android.os.Looper

/** FK1 production output: one staged mono PCM buffer, played once through
 * a static [AudioTrack] with transient media focus, or repeated by the track
 * itself until it is stopped (the metronome). No file, URL or recording.
 *
 * A static track lives in the memory that the audio server gives one app: 8 MiB
 * on a phone with 2 to 3 GB, 4 MiB below that (`AudioFlinger::setLowRamDevice`).
 * With 16-bit samples 90 seconds take 7.6 MiB; as floats they would take twice
 * that. A phone that gives less refuses the clip, and the screen says so. */
internal class ReferenceOutputFactory : PracticeAudioArbiter.StagedOutputFactory {
  private class Staged(val id: String, val samples: FloatArray, val sampleRate: Int,
                       val loop: Boolean)

  @Volatile private var appContext: Context? = null
  private var staged: Staged? = null
  private var serial = 0L

  fun attach(context: Context) { appContext = context.applicationContext }

  @Synchronized override fun stage(samples: FloatArray, sampleRate: Int, loop: Boolean): String {
    val id = "ref-${++serial}"
    staged = Staged(id, samples, sampleRate, loop)
    return id
  }

  @Synchronized override fun isStaged(assetId: String): Boolean = staged?.id == assetId

  override fun create(assetId: String): PracticeAudioArbiter.OutputPort {
    val buffer = synchronized(this) { staged }
    check(buffer != null && buffer.id == assetId) { "reference not staged" }
    val context = appContext ?: error("audio service unavailable")
    val audio = context.getSystemService(AudioManager::class.java)
      ?: error("audio service unavailable")
    return ReferenceOutputPort(context, audio, buffer.samples, buffer.sampleRate, buffer.loop)
  }
}

/** Samples from -1 to 1 (checked when staged) as 16-bit PCM. */
internal fun pcm16(samples: FloatArray) =
  ShortArray(samples.size) { Math.round(samples[it] * Short.MAX_VALUE).toShort() }

private class ReferenceOutputPort(
  private val context: Context,
  private val audio: AudioManager,
  private val samples: FloatArray,
  private val sampleRate: Int,
  private val loop: Boolean,
) : PracticeAudioArbiter.OutputPort {
  @Volatile override var onLost: (() -> Unit)? = null
  // A short sound above ours is ducked by the system; only a real loss ends it.
  private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
    if (change == AudioManager.AUDIOFOCUS_LOSS ||
      change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) onLost?.invoke()
  }
  private val unplugged = object : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) { onLost?.invoke() }
  }
  private var watching = false
  private val attributes = AudioAttributes.Builder()
    .setUsage(AudioAttributes.USAGE_MEDIA)
    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
    .build()
  private val focus: AudioFocusRequest? =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
        .setAudioAttributes(attributes)
        .setOnAudioFocusChangeListener(focusListener, Handler(Looper.getMainLooper()))
        .build()
    } else null
  private var track: AudioTrack? = null
  private var focused = false

  override fun start() {
    val granted = if (focus != null) audio.requestAudioFocus(focus)
      else @Suppress("DEPRECATION") audio.requestAudioFocus(focusListener,
        AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
    check(granted == AudioManager.AUDIOFOCUS_REQUEST_GRANTED) { "audio focus denied" }
    focused = true
    try {
      val format = AudioFormat.Builder()
        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
        .setSampleRate(sampleRate)
        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
        .build()
      val pcm = pcm16(samples)
      val created = AudioTrack(attributes, format, pcm.size * 2,
        AudioTrack.MODE_STATIC, AudioManager.AUDIO_SESSION_ID_GENERATE)
      track = created
      check(created.write(pcm, 0, pcm.size, AudioTrack.WRITE_BLOCKING) == pcm.size) {
        "reference write failed"
      }
      // Mono: one sample is one frame.
      check(!loop || created.setLoopPoints(0, pcm.size, -1) == AudioTrack.SUCCESS) {
        "reference loop failed"
      }
      // Sent by the system alone, so no export flag is needed.
      context.registerReceiver(unplugged,
        IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY))
      watching = true
      created.play()
    } catch (failure: Throwable) {
      release()
      throw failure
    }
  }

  override fun stop() {
    track?.let { if (it.playState != AudioTrack.PLAYSTATE_STOPPED) it.stop() }
  }

  override fun release() {
    onLost = null
    if (watching) {
      watching = false
      context.unregisterReceiver(unplugged)
    }
    track?.release()
    track = null
    if (!focused) return
    val abandoned = if (focus != null) audio.abandonAudioFocusRequest(focus)
      else @Suppress("DEPRECATION") audio.abandonAudioFocus(focusListener)
    check(abandoned == AudioManager.AUDIOFOCUS_REQUEST_GRANTED) { "audio focus not released" }
    focused = false
  }
}
