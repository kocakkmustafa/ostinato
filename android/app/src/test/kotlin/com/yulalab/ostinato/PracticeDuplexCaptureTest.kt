package com.yulalab.ostinato

import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioRecordingConfiguration
import org.junit.Assert.*
import org.junit.Test
import org.mockito.ArgumentCaptor
import org.mockito.Mockito
import java.util.ArrayDeque
import java.util.concurrent.Executor

/** F2.1 — play+record practice session. Hardware-free: the duplex port is a fake. */
class PracticeDuplexCaptureTest {
  private val owner = Any()
  private val a = "a".repeat(32)

  private class Result : AudioCaptureCoordinator.Reply {
    val calls = mutableListOf<String>()
    override fun success() { calls.add("ok") }
    override fun error(code: String) { calls.add(code) }
  }

  private class Output : AudioCaptureCoordinator.Output {
    val events = mutableListOf<Map<String, Any>>()
    override fun event(message: Map<String, Any>) { events.add(message) }
  }

  private class Dispatch : AudioCaptureCoordinator.CaptureDispatch {
    val hardware = ArrayDeque<() -> Unit>()
    val mains = ArrayDeque<() -> Unit>()
    val readers = mutableListOf<() -> Unit>()
    override fun hardware(task: () -> Unit) { hardware.addLast(task) }
    override fun reader(task: () -> Unit): AudioCaptureCoordinator.ReadHandle {
      readers.add(task)
      return object : AudioCaptureCoordinator.ReadHandle {
        override fun awaitExit(timeoutMs: Long) = true
      }
    }
    override fun main(task: () -> Unit) { mains.addLast(task) }
    override fun after(delayMs: Long, task: () -> Unit) {}
    fun drain() {
      while (hardware.isNotEmpty() || mains.isNotEmpty()) {
        while (hardware.isNotEmpty()) hardware.removeFirst().invoke()
        while (mains.isNotEmpty()) mains.removeFirst().invoke()
      }
    }
  }

  private open class Port(override val sampleRate: Int = 48000) : AudioCaptureCoordinator.RecorderPort {
    var reads = ArrayDeque<Int>()
    var beforeReturn: () -> Unit = {}
    var overlap = false
    val cues = mutableListOf<ShortArray>()
    var stops = 0
    var releases = 0
    var interruption: ((String) -> Unit)? = null
    var unwatchedInterruption = 0
    override fun start() {}
    override fun read(buffer: ShortArray): Int {
      val next = if (reads.isEmpty()) -1 else reads.removeFirst()
      if (next > 0) buffer.fill(16384, 0, next)
      beforeReturn()
      return next
    }
    /** False: the reader is behind, sound is always waiting. */
    var empties = true
    override fun read(buffer: ShortArray, emptied: (Int) -> Unit): Int {
      val count = read(buffer)
      if (count > 0 && empties) emptied(count)
      return count
    }
    var says: () -> RecorderPosition? = { null }
    override fun position() = says()
    override fun stop() { stops++ }
    override fun release() { releases++ }
    override fun route() = "android:TYPE_BUILTIN_MIC"
    override fun watchRoute(changed: () -> Unit) {}
    override fun unwatchRoute() {}
    override fun playCue(pcm: ShortArray) { cues.add(pcm.copyOf()) }
    override fun playbackActive() = overlap
    var cueAt: (Long) -> Boolean = { false }
    override fun cueMayBeHeardAt(atUs: Long) = cueAt(atUs)
    override fun watchInterruption(interrupted: (String) -> Unit) { interruption = interrupted }
    override fun unwatchInterruption() { interruption = null; unwatchedInterruption++ }
  }

  /** Records which mode each create asked for; record-only factories keep the default. */
  private class Factory(val port: Port, val duplexCapable: Boolean = true) :
    AudioCaptureCoordinator.RecorderFactory {
    val modes = mutableListOf<CaptureSessionMode>()
    override fun create(sampleRate: Int): AudioCaptureCoordinator.RecorderPort {
      modes.add(CaptureSessionMode.RECORD_ONLY)
      return port
    }
    override fun create(sampleRate: Int, mode: CaptureSessionMode): AudioCaptureCoordinator.RecorderPort {
      if (!duplexCapable) return super.create(sampleRate, mode)
      modes.add(mode)
      return port
    }
  }

  private fun machine(dispatch: Dispatch, factory: AudioCaptureCoordinator.RecorderFactory) =
    AudioCaptureCoordinator(factory, dispatch).also { it.foreground(owner, true) }

  private fun running(
    dispatch: Dispatch, machine: AudioCaptureCoordinator, mode: CaptureSessionMode,
    output: Output = Output(), rate: Int = 48000,
  ): Result {
    val result = Result()
    machine.bind(owner, a)
    machine.start(owner, a, rate, output, result, mode = mode)
    dispatch.drain()
    return result
  }

  @Test fun recordOnlyKeepsLegacyChunkShapeAndRefusesCues() {
    val dispatch = Dispatch(); val port = Port(); val factory = Factory(port)
    val coordinator = machine(dispatch, factory)
    val output = Output()
    assertEquals(listOf("ok"), running(dispatch, coordinator, CaptureSessionMode.RECORD_ONLY, output).calls)
    assertEquals(listOf(CaptureSessionMode.RECORD_ONLY), factory.modes)
    assertNotNull(port.interruption) // O2-062-T1: a silenced microphone is watched here too
    val cue = Result()
    coordinator.playCue(owner, a, doubleArrayOf(0.5), 48000, cue)
    assertEquals(listOf("playback_not_enabled"), cue.calls)
    port.reads.addLast(4)
    dispatch.readers.single().invoke(); dispatch.drain()
    val chunk = output.events.first { it["type"] == "chunk" }
    assertEquals(setOf("type", "attemptId", "samples", "sampleRate", "t"), chunk.keys)
  }

  @Test fun duplexChunkReportsPlaybackOverlap() {
    val dispatch = Dispatch(); val port = Port(); val coordinator = machine(dispatch, Factory(port))
    val output = Output()
    assertEquals(listOf("ok"), running(dispatch, coordinator, CaptureSessionMode.PLAY_AND_RECORD, output).calls)
    port.overlap = true
    port.reads.addLast(4)
    dispatch.readers.single().invoke(); dispatch.drain()
    val chunk = output.events.first { it["type"] == "chunk" }
    assertEquals(true, chunk["playbackActive"])
    assertEquals(48000, chunk["sampleRate"])
  }

  @Test fun aStallOfTheMainThreadLosesNoSoundAndStaysBounded() {
    for ((read, kept) in listOf(10 to 10, 500 to AudioCaptureCoordinator.MAX_WAITING_CHUNKS)) {
      val dispatch = Dispatch(); val port = Port(); val coordinator = machine(dispatch, Factory(port))
      val output = Output()
      running(dispatch, coordinator, CaptureSessionMode.PLAY_AND_RECORD, output)
      repeat(read) { port.reads.addLast(4096) }
      dispatch.readers.single().invoke() // nothing reaches the main thread meanwhile
      dispatch.drain()
      assertEquals(kept, output.events.count { it["type"] == "chunk" })
    }
    assertTrue(AudioCaptureCoordinator.MAX_WAITING_CHUNKS <= 64)
    // The main thread catches up: the same attempt hears the next burst as well.
    val max = AudioCaptureCoordinator.MAX_WAITING_CHUNKS
    val dispatch = Dispatch(); var done = 0
    val port = object : Port() {
      override fun read(buffer: ShortArray): Int {
        if (done++ == max) dispatch.drain()
        return super.read(buffer)
      }
    }
    val coordinator = machine(dispatch, Factory(port)); val output = Output()
    running(dispatch, coordinator, CaptureSessionMode.PLAY_AND_RECORD, output)
    repeat(2 * max) { port.reads.addLast(4096) }
    dispatch.readers.single().invoke()
    dispatch.drain()
    assertEquals(2 * max, output.events.count { it["type"] == "chunk" })
  }

  /** Starts of the buffers that reach Dart when read i returns [late] of i µs too late. */
  private fun deliveredStarts(
    reads: Int, settleMs: Int, empties: (Int) -> Boolean = { true },
    says: (Int, Long) -> RecorderPosition? = { _, _ -> null }, late: (Int) -> Long,
  ): List<Long> {
    val dispatch = Dispatch(); val port = Port(); val output = Output()
    var nowNs = 0L; var done = 0
    port.beforeReturn = {
      port.empties = empties(done)
      nowNs = ((done + 1L) * 4096 * 1_000_000 / 48000 + late(done)) * 1000 + 1_000_000_000; done++
    }
    port.says = { says(done, nowNs / 1000) }
    repeat(reads) { port.reads.addLast(4096) }
    val coordinator = AudioCaptureCoordinator(Factory(port), dispatch, settleMs = settleMs,
      nowNs = { nowNs }).also { it.foreground(owner, true) }
    running(dispatch, coordinator, CaptureSessionMode.PLAY_AND_RECORD, output)
    dispatch.readers.single().invoke(); dispatch.drain()
    return output.events.filter { it["type"] == "chunk" }.map { it["t"] as Long }
  }

  @Test fun aReaderThatStaysBehindLeavesNoHole() {
    for (lost in listOf(false, true)) {
      val starts = deliveredStarts(32, settleMs = 0, empties = { it < 8 || lost }) {
        if (it >= 8) 200_000 else 0
      }
      val steps = starts.zipWithNext { a, b -> b - a - 4096L * 1_000_000 / 48000 }
      assertEquals("$lost $steps", if (lost) 1 else 0, steps.count { it > 20_000 })
    }
  }

  /** The same reads twice: only the recorder's own count tells late reads from lost sound. */
  @Test fun theRecordersOwnCountDecidesWhetherSoundWasLost() {
    for (lostUs in listOf(0L, 200_000L)) {
      val starts = deliveredStarts(60, settleMs = 0, says = { read, nowUs ->
        val origin = 1_000_000 + if (read > 8) lostUs else 0L
        if (nowUs <= origin) null else RecorderPosition((nowUs - origin) * 48000 / 1_000_000, nowUs)
      }) { if (it >= 8) 200_000 else 0 }
      val holes = starts.zipWithNext { a, b -> b - a - 4096L * 1_000_000 / 48000 }
        .filter { kotlin.math.abs(it) > 20_000 }
      assertEquals("$lostUs $holes", if (lostUs > 0) 1 else 0, holes.size)
      if (lostUs > 0) assertEquals(200_000.0, holes.single().toDouble(), 2_000.0)
    }
  }

  @Test fun aRecorderThatFailsToAnswerDoesNotEndTheCapture() {
    val starts = deliveredStarts(30, settleMs = 0, says = { _, _ -> throw IllegalStateException() }) { 0 }
    assertEquals(30, starts.size)
  }

  @Test fun lateReadsReachDartAsOneUnbrokenRecording() {
    val starts = deliveredStarts(30, settleMs = 0) { if (it % 5 == 2) 36_000 else 0 }
    assertEquals(30, starts.size)
    val steps = starts.zipWithNext { a, b -> b - a - 4096L * 1_000_000 / 48000 }
    assertTrue("$steps", steps.all { kotlin.math.abs(it) <= 2_000 })
  }

  /** Whether app sound was audible is asked when a buffer is read. For one that waited long, the
   * answer comes too late, so it must not say "certainly the learner". */
  @Test fun aBufferThatWaitedLongIsNotCalledFreeOfAppSound() {
    val dispatch = Dispatch(); val port = Port(); val output = Output()
    var nowNs = 0L; var done = 0
    // A cue ended in the middle of the wait; now nothing plays any more.
    val cueEnd = 1_000_000L + 10 * 4096L * 1_000_000 / 48000
    port.cueAt = { it < cueEnd - 1_000 }
    val late = List(20) { if (it in 8..13) 600_000L - (it - 8) * 85_333L else 0L }
    port.beforeReturn = {
      nowNs = ((done + 1L) * 4096 * 1_000_000 / 48000 + late[done]) * 1000 + 1_000_000_000; done++
    }
    repeat(20) { port.reads.addLast(4096) }
    val coordinator = AudioCaptureCoordinator(Factory(port), dispatch, settleMs = 0,
      nowNs = { nowNs }).also { it.foreground(owner, true) }
    running(dispatch, coordinator, CaptureSessionMode.PLAY_AND_RECORD, output)
    dispatch.readers.single().invoke(); dispatch.drain()
    val active = output.events.filter { it["type"] == "chunk" }.map { it["playbackActive"] }
    assertEquals(List(20) { it == 8 || it == 9 }, active)
  }

  @Test fun cueTimesKnowUntilWhenACueMayBeHeard() {
    var now = 5_000_000_000L
    val cues = CueTimes(nowNs = { now })
    assertFalse(cues.mayBeHeardAt(5_000_000)) // no cue at all: practice with clicks only
    cues.queued(48_000, 48_000)
    cues.queued(48_000, 48_000) // waits for the first
    assertTrue(cues.mayBeHeardAt(6_900_000))
    now = 20_000_000_000L
    assertTrue(cues.mayBeHeardAt(6_900_000)) // also when asked much later
    assertFalse(cues.mayBeHeardAt(9_000_000))
    cues.queued(48_000, 48_000)
    assertTrue(cues.mayBeHeardAt(20_900_000))
    assertFalse(cues.mayBeHeardAt(23_000_000))
  }

  @Test fun theFirstMomentIsNotHandedOut() {
    val starts = deliveredStarts(20, settleMs = CaptureClock.SETTLE_MS) { if (it == 0) 50_000 else 0 }
    assertTrue("${starts.size}", starts.size in 15..19)
    val skipped = 20 - starts.size
    assertEquals(1_000_000.0 + skipped * 4096.0 * 1_000_000 / 48000, starts.first().toDouble(), 2_000.0)
  }

  @Test fun buffersDroppedInALongStallLeaveAHole() {
    val dispatch = Dispatch(); val port = Port(); val output = Output()
    val most = AudioCaptureCoordinator.MAX_WAITING_CHUNKS
    var nowNs = 1_000_000_000L; var done = 0
    port.beforeReturn = {
      done++
      nowNs += 4096L * 1_000_000_000 / 48000
      if (done == most + 5) while (dispatch.mains.isNotEmpty()) dispatch.mains.removeFirst().invoke()
    }
    repeat(most + 10) { port.reads.addLast(4096) }
    val coordinator = AudioCaptureCoordinator(Factory(port), dispatch, nowNs = { nowNs })
      .also { it.foreground(owner, true) }
    running(dispatch, coordinator, CaptureSessionMode.PLAY_AND_RECORD, output)
    dispatch.readers.single().invoke(); dispatch.drain()
    val starts = output.events.filter { it["type"] == "chunk" }.map { it["t"] as Long }
    val steps = starts.zipWithNext { a, b -> b - a - 4096L * 1_000_000 / 48000 }
    assertEquals(1, steps.count { it > 20_000 })
    assertEquals(4 * 4096.0 * 1_000_000 / 48000, steps.max().toDouble(), 2_000.0)
  }

  @Test fun duplexOnRecordOnlyFactoryFailsClosed() {
    val dispatch = Dispatch(); val port = Port()
    val coordinator = machine(dispatch, Factory(port, duplexCapable = false))
    val result = running(dispatch, coordinator, CaptureSessionMode.PLAY_AND_RECORD)
    assertEquals(listOf("setup_failed"), result.calls)
    assertEquals("clear", coordinator.closeState()["phase"])
  }

  @Test fun cueIsScaledAndValidatedInsideTheRunningAttempt() {
    val dispatch = Dispatch(); val port = Port(); val coordinator = machine(dispatch, Factory(port))
    running(dispatch, coordinator, CaptureSessionMode.PLAY_AND_RECORD)
    val ok = Result()
    coordinator.playCue(owner, a, doubleArrayOf(0.0, 0.5, -1.0), 48000, ok)
    assertEquals(listOf("ok"), ok.calls)
    assertArrayEquals(shortArrayOf(0, 16384, -32767), port.cues.single())

    val wrongRate = Result()
    coordinator.playCue(owner, a, doubleArrayOf(0.1), 44100, wrongRate)
    assertEquals(listOf("unsupported_sample_rate"), wrongRate.calls)
    val clipped = Result()
    coordinator.playCue(owner, a, doubleArrayOf(1.5), 48000, clipped)
    assertEquals(listOf("bad_args"), clipped.calls)
    val nan = Result()
    coordinator.playCue(owner, a, doubleArrayOf(Double.NaN), 48000, nan)
    assertEquals(listOf("bad_args"), nan.calls)
    val tooLong = Result()
    coordinator.playCue(owner, a, DoubleArray(48000 * MAX_CUE_SECONDS + 1), 48000, tooLong)
    assertEquals(listOf("bad_args"), tooLong.calls)
    val empty = Result()
    coordinator.playCue(owner, a, DoubleArray(0), 48000, empty)
    assertEquals(listOf("bad_args"), empty.calls)
    val foreign = Result()
    coordinator.playCue(Any(), a, doubleArrayOf(0.1), 48000, foreign)
    assertEquals(listOf("playback_unavailable"), foreign.calls)
    assertEquals(1, port.cues.size)
  }

  @Test fun cueAfterStopIsRefusedAndPortIsReleasedOnce() {
    val dispatch = Dispatch(); val port = Port(); val coordinator = machine(dispatch, Factory(port))
    running(dispatch, coordinator, CaptureSessionMode.PLAY_AND_RECORD)
    val stopped = Result()
    coordinator.stop(owner, a, stopped)
    val late = Result()
    coordinator.playCue(owner, a, doubleArrayOf(0.1), 48000, late)
    assertEquals(listOf("playback_unavailable"), late.calls)
    dispatch.drain()
    assertEquals(listOf("ok"), stopped.calls)
    assertEquals(1, port.stops)
    assertEquals(1, port.releases)
    assertEquals(1, port.unwatchedInterruption)
    assertTrue(port.cues.isEmpty())
  }

  @Test fun focusLossInterruptsAndReleasesTheDuplexAttempt() {
    val dispatch = Dispatch(); val port = Port(); val coordinator = machine(dispatch, Factory(port))
    val output = Output()
    running(dispatch, coordinator, CaptureSessionMode.PLAY_AND_RECORD, output)
    val interrupt = port.interruption!!
    interrupt("audio_focus_lost")
    dispatch.drain()
    assertTrue(output.events.any { it["type"] == "interrupted" && it["reason"] == "audio_focus_lost" })
    assertEquals(1, port.releases)
    assertEquals("clear", coordinator.closeState()["phase"])
    // A late duplicate callback after close is inert.
    interrupt("audio_focus_lost")
    dispatch.drain()
    assertEquals(1, output.events.count { it["type"] == "interrupted" })
  }

  /** The decision alone: own or foreign recording, silenced or not, stopped, quick changes. */
  @Test fun silencedDecisionCases() {
    val own = 7; val other = 8
    var reports = 0
    val watch = SilencedRecordingWatch(own) { reports++ }
    watch.update(emptyList())
    watch.update(listOf(ActiveRecording(own, silenced = false)))
    assertEquals("not silenced", 0, reports)
    watch.update(listOf(ActiveRecording(other, silenced = true), ActiveRecording(own, silenced = false)))
    watch.update(listOf(ActiveRecording(other, silenced = true)))
    assertEquals("another session's recording", 0, reports)
    watch.update(listOf(ActiveRecording(other, silenced = false), ActiveRecording(own, silenced = true)))
    assertEquals("silenced", 1, reports)
    watch.update(listOf(ActiveRecording(own, silenced = false)))
    watch.update(listOf(ActiveRecording(own, silenced = true)))
    assertEquals("two quick changes report once", 1, reports)

    var late = 0
    val stopped = SilencedRecordingWatch(own) { late++ }
    stopped.close()
    stopped.update(listOf(ActiveRecording(own, silenced = true)))
    assertEquals("stopped capture", 0, late)
  }

  @Test fun silencedRecordOnlyAttemptClosesOnce() {
    val dispatch = Dispatch(); val port = Port(); val coordinator = machine(dispatch, Factory(port))
    val output = Output()
    running(dispatch, coordinator, CaptureSessionMode.RECORD_ONLY, output)
    val silenced = port.interruption!!
    silenced("microphone_silenced")
    silenced("microphone_silenced") // queued before the first one closed the attempt
    dispatch.drain()
    val interruptions = output.events.filter { it["type"] == "interrupted" }
    assertEquals(listOf(mapOf("type" to "interrupted", "attemptId" to a,
      "reason" to "microphone_silenced")), interruptions)
    assertEquals(1, port.stops)
    assertEquals(1, port.releases)
    assertEquals(1, port.unwatchedInterruption)
    assertEquals("clear", coordinator.closeState()["phase"])
  }

  /** A call is already running: the port reports while it is being watched. */
  @Test fun microphoneTakenBeforeTheStartClosesAfterTheStartReply() {
    val dispatch = Dispatch()
    val port = object : Port() {
      override fun watchInterruption(interrupted: (String) -> Unit) {
        super.watchInterruption(interrupted)
        interrupted("microphone_silenced")
      }
    }
    val coordinator = machine(dispatch, Factory(port))
    val output = Output()
    val started = running(dispatch, coordinator, CaptureSessionMode.RECORD_ONLY, output)
    assertEquals(listOf("ok"), started.calls)
    assertEquals(listOf("routeChanged", "interrupted"), output.events.map { it["type"] })
    assertEquals(1, port.releases)
    assertEquals("clear", coordinator.closeState()["phase"])
  }

  @Test fun stoppedRecordOnlyAttemptIgnoresLateSilence() {
    val dispatch = Dispatch(); val port = Port(); val coordinator = machine(dispatch, Factory(port))
    val output = Output()
    running(dispatch, coordinator, CaptureSessionMode.RECORD_ONLY, output)
    val silenced = port.interruption!!
    val stopped = Result()
    coordinator.stop(owner, a, stopped)
    assertEquals(1, port.unwatchedInterruption)
    silenced("microphone_silenced")
    dispatch.drain()
    assertEquals(listOf("ok"), stopped.calls)
    assertEquals(1, port.releases)
    assertTrue(output.events.none { it["type"] == "interrupted" })
  }

  private fun recording(session: Int, silenced: Boolean): AudioRecordingConfiguration =
    Mockito.mock(AudioRecordingConfiguration::class.java).also {
      Mockito.`when`(it.clientAudioSessionId).thenReturn(session)
      Mockito.`when`(it.isClientSilenced).thenReturn(silenced)
    }

  /** The real port on a mocked [AudioRecord]; the executor runs callbacks at once. */
  @Test fun recorderPortRegistersReadsOnceAndUnregisters() {
    val direct = Executor { it.run() }
    val quiet = recording(7, silenced = false)
    val taken = recording(7, silenced = true)
    for (alreadyTaken in listOf(false, true)) {
      val record = Mockito.mock(AudioRecord::class.java)
      Mockito.`when`(record.audioSessionId).thenReturn(7)
      Mockito.`when`(record.activeRecordingConfiguration).thenReturn(if (alreadyTaken) taken else quiet)
      val port = AndroidRecorderPort(record, sdkInt = 29) { direct }
      val reasons = mutableListOf<String>()
      port.watchInterruption { reasons.add(it) }
      val callback = ArgumentCaptor.forClass(AudioManager.AudioRecordingCallback::class.java)
      Mockito.verify(record).registerAudioRecordingCallback(Mockito.eq(direct) ?: direct,
        callback.capture() ?: object : AudioManager.AudioRecordingCallback() {})
      // Registered first, then read once: a change between the two cannot be missed.
      val order = Mockito.inOrder(record)
      order.verify(record).registerAudioRecordingCallback(direct, callback.value)
      order.verify(record, Mockito.times(1)).activeRecordingConfiguration
      assertEquals(if (alreadyTaken) listOf("microphone_silenced") else emptyList<String>(), reasons)
      callback.value.onRecordingConfigChanged(mutableListOf(taken))
      callback.value.onRecordingConfigChanged(mutableListOf(quiet))
      callback.value.onRecordingConfigChanged(mutableListOf(taken))
      assertEquals(listOf("microphone_silenced"), reasons)
      port.unwatchInterruption()
      port.unwatchInterruption()
      Mockito.verify(record, Mockito.times(1)).unregisterAudioRecordingCallback(callback.value)
    }

    // Stopped before anything happened: a callback already on its way stays silent.
    val record = Mockito.mock(AudioRecord::class.java)
    Mockito.`when`(record.audioSessionId).thenReturn(7)
    val port = AndroidRecorderPort(record, sdkInt = 36) { direct }
    val reasons = mutableListOf<String>()
    port.watchInterruption { reasons.add(it) } // no active configuration yet: no verdict
    val callback = ArgumentCaptor.forClass(AudioManager.AudioRecordingCallback::class.java)
    Mockito.verify(record).registerAudioRecordingCallback(Mockito.eq(direct) ?: direct,
      callback.capture() ?: object : AudioManager.AudioRecordingCallback() {})
    port.unwatchInterruption()
    callback.value.onRecordingConfigChanged(mutableListOf(taken))
    assertTrue(reasons.isEmpty())
  }

  /** First what waits, then the rest: only a buffer that was not full of waiting sound was empty. */
  @Test fun recorderPortSaysWhenNoSoundWaits() {
    val waits = AudioRecord.READ_NON_BLOCKING; val blocks = AudioRecord.READ_BLOCKING
    fun read(waiting: Int, rest: Int, stopped: Boolean = false): Triple<Int, List<Int>, AudioRecord> {
      val record = Mockito.mock(AudioRecord::class.java)
      val buffer = ShortArray(4096)
      Mockito.`when`(record.bufferSizeInFrames).thenReturn(48_000)
      Mockito.`when`(record.read(buffer, 0, 4096, waits)).thenReturn(waiting)
      Mockito.`when`(record.read(buffer, 1000, 3096, blocks)).thenReturn(rest)
      val port = AndroidRecorderPort(record, sdkInt = 28)
      assertEquals(48_000, port.bufferFrames)
      if (stopped) port.stop()
      val empty = mutableListOf<Int>()
      return Triple(port.read(buffer) { empty.add(it) }, empty, record)
    }
    val (count, empty, _) = read(waiting = 1000, rest = 3096)
    assertEquals(4096, count)
    assertEquals(listOf(1000), empty)
    val (full, none, _) = read(waiting = 4096, rest = 0)
    assertEquals(4096, full)
    assertTrue(none.isEmpty())
    assertEquals(-6, read(waiting = 1000, rest = -6).first)
    assertEquals(-3, read(waiting = -3, rest = 0).first)
    // After a stop nothing more comes: no read that waits for it.
    val (left, _, record) = read(waiting = 1000, rest = 3096, stopped = true)
    assertEquals(1000, left)
    Mockito.verify(record, Mockito.never())
      .read(Mockito.any() ?: ShortArray(0), Mockito.anyInt(), Mockito.anyInt(), Mockito.eq(blocks))
  }

  @Test fun recorderPortSurvivesAFailingAudioService() {
    val record = Mockito.mock(AudioRecord::class.java)
    Mockito.doThrow(IllegalStateException("gone")).`when`(record)
      .unregisterAudioRecordingCallback(Mockito.any() ?: object : AudioManager.AudioRecordingCallback() {})
    val port = AndroidRecorderPort(record, sdkInt = 29) { Executor { it.run() } }
    port.watchInterruption { fail("not silenced") }
    port.unwatchInterruption() // must not throw: it would block the next start
  }

  @Test fun recorderPortBeforeAndroid10DoesNotWatch() {
    val record = Mockito.mock(AudioRecord::class.java)
    val port = AndroidRecorderPort(record, sdkInt = 28) { throw AssertionError("no executor needed") }
    port.watchInterruption { fail("not watched") }
    port.unwatchInterruption()
    Mockito.verifyNoInteractions(record)
  }

  @Test fun sessionModeWireIsOptionalAndExact() {
    val base = mapOf("attemptId" to a, "sampleRate" to 48000, "ownerToken" to "b".repeat(32),
      "engineGeneration" to 1, "contextGeneration" to 0)
    assertEquals(CaptureSessionMode.RECORD_ONLY, parseCaptureSessionMode(base))
    val duplex = base + ("sessionMode" to "playAndRecord")
    assertEquals(CaptureSessionMode.PLAY_AND_RECORD, parseCaptureSessionMode(duplex))
    assertNull(parseCaptureSessionMode(base + ("sessionMode" to "recordOnly")))
    assertNull(parseCaptureSessionMode(base + ("sessionMode" to null)))
    assertNull(parseCaptureStartClaim(duplex))
    assertNotNull(parseCaptureStartClaim(withoutSessionMode(duplex)))
    assertEquals(parseCaptureStartClaim(base), parseCaptureStartClaim(withoutSessionMode(duplex)))
  }

  @Test fun overlapTrackerCoversQueuedFramesPlusTail() {
    var now = 0L
    val tracker = PlaybackOverlapTracker(tailNs = 100, nowNs = { now })
    assertFalse(tracker.isActive(0))
    tracker.queued(480)
    assertTrue(tracker.isActive(0))
    now = 50
    assertTrue(tracker.isActive(480)) // fully consumed, still inside tail
    now = 151
    assertFalse(tracker.isActive(480))
    assertTrue(tracker.isActive(null)) // unreadable head is never "silent"
    now = 300
    tracker.reset()
    assertFalse(tracker.isActive(0))
  }
}
