package com.yulalab.ostinato

import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioRecordingConfiguration
import android.media.AudioTrack
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.ArgumentCaptor
import org.mockito.Mockito
import org.robolectric.RobolectricTestRunner
import java.util.concurrent.Executor

/** O2-065 (P2-6): practice records and plays, so it hears of a silenced microphone like the tuner
 * does. The real play+record port and the real recorder port on a mocked device. */
@RunWith(RobolectricTestRunner::class)
class PracticeDuplexInterruptionTest {
  private val direct = Executor { it.run() }
  private val record = Mockito.mock(AudioRecord::class.java).also {
    Mockito.`when`(it.audioSessionId).thenReturn(7)
  }

  private fun port(sdkInt: Int) = AndroidDuplexPort(
    AndroidRecorderPort(record, sdkInt = sdkInt) { direct },
    Mockito.mock(AudioTrack::class.java),
    Mockito.mock(AudioManager::class.java),
  )

  private fun recording(silenced: Boolean): AudioRecordingConfiguration =
    Mockito.mock(AudioRecordingConfiguration::class.java).also {
      Mockito.`when`(it.clientAudioSessionId).thenReturn(7)
      Mockito.`when`(it.isClientSilenced).thenReturn(silenced)
    }

  private fun registered(): AudioManager.AudioRecordingCallback {
    val callback = ArgumentCaptor.forClass(AudioManager.AudioRecordingCallback::class.java)
    Mockito.verify(record).registerAudioRecordingCallback(Mockito.eq(direct) ?: direct,
      callback.capture() ?: object : AudioManager.AudioRecordingCallback() {})
    return callback.value
  }

  @Test fun practiceHearsOfASilencedMicrophoneOnceAndLetsGo() {
    val quiet = recording(silenced = false)
    val taken = recording(silenced = true)
    val practice = port(sdkInt = 29)
    val reasons = mutableListOf<String>()
    practice.watchInterruption { reasons.add(it) }
    val callback = registered()
    callback.onRecordingConfigChanged(mutableListOf(quiet))
    assertEquals(emptyList<String>(), reasons)
    callback.onRecordingConfigChanged(mutableListOf(taken))
    callback.onRecordingConfigChanged(mutableListOf(taken))
    assertEquals(listOf("microphone_silenced"), reasons)
    practice.unwatchInterruption()
    practice.unwatchInterruption()
    Mockito.verify(record, Mockito.times(1)).unregisterAudioRecordingCallback(callback)
  }

  @Test fun aCallbackOnItsWayAfterTheEndStaysSilent() {
    val taken = recording(silenced = true)
    val practice = port(sdkInt = 29)
    val reasons = mutableListOf<String>()
    practice.watchInterruption { reasons.add(it) }
    val callback = registered()
    practice.unwatchInterruption()
    callback.onRecordingConfigChanged(mutableListOf(taken))
    assertEquals(emptyList<String>(), reasons)
  }

  /** A known limit: these versions do not say that a microphone is silenced. */
  @Test fun androidSevenToNineWatchNothing() {
    val practice = port(sdkInt = 28)
    practice.watchInterruption { throw AssertionError("not watched") }
    practice.unwatchInterruption()
    Mockito.verify(record, Mockito.never()).registerAudioRecordingCallback(
      Mockito.any() ?: direct, Mockito.any() ?: object : AudioManager.AudioRecordingCallback() {})
  }
}
