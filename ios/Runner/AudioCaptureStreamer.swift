import AVFoundation
import Flutter
import UIKit

/// A stop request can fence callbacks while hardware startup is still blocked.
final class CaptureFence {
  private let lock = NSLock()
  private var cancelled = false
  func cancel() { lock.lock(); cancelled = true; lock.unlock() }
  var isCancelled: Bool {
    lock.lock(); defer { lock.unlock() }
    return cancelled
  }
}

enum CaptureHardwareError: Error, Equatable { case cancelled, unsupportedRate }

/// A fake can exercise the coordinator without requesting microphone access.
protocol CaptureHardware: AnyObject {
  func start(
    rate: Int,
    fence: CaptureFence,
    onChunk: @escaping (Data, Int, Int64, @escaping () -> Void) -> Void
  ) throws -> String
  func stop() throws
  /// The input that is being heard, in the words of [start]; nil when there is
  /// none or the hardware no longer runs. Asked on main, only while a capture
  /// runs.
  var inputRoute: String? { get }
}

extension CaptureHardware {
  /// Hardware that cannot tell counts as changed.
  var inputRoute: String? { nil }
}

/// What [CaptureHardware.start] answers when the system names no input yet.
let unknownCaptureRoute = "ios:Unknown"

/// F2.1: capture hardware that can also play short cues inside the same
/// attempt. The extra Bool on each chunk is "app output may have been audible
/// during this window" (for a later low-confidence mark).
protocol DuplexCaptureHardware: CaptureHardware {
  func start(
    rate: Int,
    mode: PracticeAudioSessionMode,
    fence: CaptureFence,
    onChunk: @escaping (Data, Int, Int64, Bool, @escaping () -> Void) -> Void
  ) throws -> String
  /// Runs on the capture worker; must not block for the cue's duration.
  func playCue(samples: [Float], sampleRate: Int) throws
}

enum CuePlaybackError: Error, Equatable { case unavailable, unsupportedRate }

/// F2.2: one endless click stream. Beat `n` is output frame
/// `n * framesPerBeat` of the stream (Dart reference:
/// `lib/app/practice/loop/metronome.dart`).
struct MetronomeStreamSpec {
  let framesPerBeat: Int
  let beatsPerBar: Int
  let accent: [Float]
  let beat: [Float]
  let leadInSeconds: Double
  /// Distance between the clicks of each bar in half beats: 2 = every quarter,
  /// 3 = every dotted quarter (6/8). After `leadClicks` the bars of
  /// `loopClicks` repeat without end.
  var leadClicks: [Int] = []
  var loopClicks: [Int] = [2]

  var isValid: Bool {
    func click(_ c: [Float]) -> Bool {
      !c.isEmpty && c.count < framesPerBeat && c.allSatisfy { $0.isFinite && abs($0) <= 1 }
    }
    return framesPerBeat > 0 && (1...12).contains(beatsPerBar) &&
      !loopClicks.isEmpty && leadClicks.count + loopClicks.count <= 1024 &&
      (leadClicks + loopClicks).allSatisfy {
        ($0 == 2 || $0 == 3) && beatsPerBar * 2 % $0 == 0
      } &&
      leadInSeconds >= 0 && leadInSeconds <= 2 && click(accent) && click(beat)
  }

  var framesPerBar: Int { framesPerBeat * beatsPerBar }

  /// Whole bars one after the other, played or looped by the player:
  /// sample-exact click spacing by construction. `out` starts silent and holds
  /// `clicks.count * framesPerBar` frames.
  func render(_ clicks: [Int], into out: UnsafeMutableBufferPointer<Float>) {
    for (bar, spacing) in clicks.enumerated() {
      for tick in stride(from: 0, to: beatsPerBar * 2, by: spacing) {
        let click = tick == 0 ? accent : beat
        let at = bar * framesPerBar + tick * framesPerBeat / 2
        for (k, v) in click.enumerated() where at + k < out.count { out[at + k] += v }
      }
    }
  }
}

/// Duplex hardware that can also run the click stream. A separate protocol so
/// existing duplex fakes keep compiling. The click is band-limited (6 kHz, above
/// the ≤4 kHz detector band, E50 M1), so it does NOT mark `playbackActive`.
protocol MetronomeCaptureHardware: DuplexCaptureHardware {
  /// Returns (anchor µs on the capture clock for frame 0, output latency µs not
  /// included in the anchor).
  func startMetronome(_ spec: MetronomeStreamSpec, sampleRate: Int) throws -> (Int64, Int64)
  func stopMetronome()
}

/// A cue longer than this is rejected rather than queued.
let maxCueSeconds = 2

/// Hardware-free overlap bookkeeping. A cue counts as possibly audible from
/// scheduling until its played-back callback plus [tail] (output latency and
/// room decay; a per-route calibrated value replaces this in F3.5).
final class PlaybackOverlapTracker {
  private let lock = NSLock()
  private let tailNs: UInt64
  private let now: () -> UInt64
  private var pending = 0
  private var tailUntil: UInt64 = 0

  init(tailNs: UInt64 = 300_000_000,
       now: @escaping () -> UInt64 = { DispatchTime.now().uptimeNanoseconds }) {
    self.tailNs = tailNs
    self.now = now
  }

  func scheduled() {
    lock.lock(); pending += 1; tailUntil = now() + tailNs; lock.unlock()
  }

  func playedBack() {
    lock.lock(); pending = max(0, pending - 1); tailUntil = now() + tailNs; lock.unlock()
  }

  var isActive: Bool {
    lock.lock(); defer { lock.unlock() }
    return pending > 0 || now() < tailUntil
  }

  func reset() {
    lock.lock(); pending = 0; tailUntil = 0; lock.unlock()
  }
}

/// Buffers that wait for the main thread. The practice grid ends on a hole in
/// the capture clock, so a short stall there may not drop one: the limit is
/// about 1.4 to 3.2 s of sound, by buffer size. It stays bounded (about 1 MB).
final class CaptureBacklog {
  static let limit = 32
  private let lock = NSLock()
  private var waiting = 0
  func take() -> Bool {
    lock.lock(); defer { lock.unlock() }
    guard waiting < Self.limit else { return false }
    waiting += 1
    return true
  }
  func give() { lock.lock(); waiting = max(0, waiting - 1); lock.unlock() }
}

/// The one engine of the capture hardware. An engine whose output graph was
/// touched ends with its attempt, inside the close: "closed" is said only when
/// the system has given its audio unit back, and no later start waits for that.
/// A record-only engine is kept and used again.
final class CaptureEngineSlot<Engine: AnyObject> {
  private let make: () -> Engine
  private(set) var held: Engine?
  // Touching mainMixerNode permanently wires the engine's output node. A later
  // record-only (`.record`) attempt must not inherit that output graph.
  private var outputGraphUsed = false

  init(make: @escaping () -> Engine) { self.make = make }

  var engine: Engine {
    if let held = held { return held }
    let made = make()
    held = made
    return made
  }

  func willUseOutputGraph() { outputGraphUsed = true }

  func endAttempt() {
    guard outputGraphUsed else { return }
    held = nil
    outputGraphUsed = false
  }
}

/// All AVAudioEngine/AVAudioSession calls run on one serial worker.
final class AVEngineCaptureHardware: MetronomeCaptureHardware {
  private let slot = CaptureEngineSlot { AVAudioEngine() }
  private var engine: AVAudioEngine { slot.engine }
  private let sessionPolicy: PracticeAudioSessionPolicy
  private let backlog = CaptureBacklog()
  private var tapInstalled = false
  private var player: AVAudioPlayerNode?
  private var playerFormat: AVAudioFormat?
  private var metronome: AVAudioPlayerNode?
  private let overlap = PlaybackOverlapTracker()

  init(sessionPolicy: PracticeAudioSessionPolicy = .shared) {
    self.sessionPolicy = sessionPolicy
  }

  func start(
    rate: Int,
    fence: CaptureFence,
    onChunk: @escaping (Data, Int, Int64, @escaping () -> Void) -> Void
  ) throws -> String {
    try start(rate: rate, mode: .recordOnly, fence: fence) { data, rate, stamp, _, finish in
      onChunk(data, rate, stamp, finish)
    }
  }

  func start(
    rate: Int,
    mode: PracticeAudioSessionMode,
    fence: CaptureFence,
    onChunk: @escaping (Data, Int, Int64, Bool, @escaping () -> Void) -> Void
  ) throws -> String {
    try sessionPolicy.activateInput(rate: rate, fence: fence, mode: mode)

    // The requested sample rate is only a preference; send the actual rate.
    let input = engine.inputNode
    let format = input.inputFormat(forBus: 0)
    guard format.channelCount > 0,
          format.sampleRate == 44100 || format.sampleRate == 48000 else {
      throw CaptureHardwareError.unsupportedRate
    }
    if fence.isCancelled { throw CaptureHardwareError.cancelled }
    if mode == .playAndRecord {
      // Only the duplex attempt touches the output graph; a record-only
      // session never instantiates mainMixerNode/outputNode.
      guard let cueFormat = AVAudioFormat(standardFormatWithSampleRate: Double(rate),
                                          channels: 1) else {
        throw CaptureHardwareError.unsupportedRate
      }
      let node = AVAudioPlayerNode()
      slot.willUseOutputGraph()
      engine.attach(node)
      engine.connect(node, to: engine.mainMixerNode, format: cueFormat)
      player = node
      playerFormat = cueFormat
    }
    let overlap = self.overlap
    let duplex = mode == .playAndRecord
    input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, time in
      guard let self = self, !fence.isCancelled,
            self.backlog.take() else { return }
      guard let channelData = buffer.floatChannelData else {
        self.backlog.give(); return
      }
      let frames = Int(buffer.frameLength), channels = Int(buffer.format.channelCount)
      guard frames > 0 && channels > 0 else {
        self.backlog.give(); return
      }
      var mono = [Double](repeating: 0, count: frames)
      for channel in 0..<channels {
        for frame in 0..<frames {
          mono[frame] += Double(channelData[channel][frame]) / Double(channels)
        }
      }
      let data = mono.withUnsafeBufferPointer { Data(buffer: $0) }
      for index in mono.indices { mono[index] = 0 }
      let stamp = Int64(AVAudioTime.seconds(forHostTime: time.hostTime) * 1_000_000)
      let playing = duplex && overlap.isActive
      onChunk(data, Int(buffer.format.sampleRate), stamp, playing) {
        self.backlog.give()
      }
    }
    tapInstalled = true
    if fence.isCancelled { throw CaptureHardwareError.cancelled }
    try engine.start()
    if fence.isCancelled { throw CaptureHardwareError.cancelled }
    player?.play()
    return portRoute ?? unknownCaptureRoute
  }

  private var portRoute: String? {
    sessionPolicy.currentInputPort.map {
      "ios:\($0 == .builtInMic ? "BuiltInMic" : $0.rawValue)"
    }
  }

  var inputRoute: String? { slot.held?.isRunning == true ? portRoute : nil }

  func playCue(samples: [Float], sampleRate: Int) throws {
    guard let player = player, let format = playerFormat, engine.isRunning else {
      throw CuePlaybackError.unavailable
    }
    guard Int(format.sampleRate) == sampleRate else { throw CuePlaybackError.unsupportedRate }
    guard let buffer = AVAudioPCMBuffer(pcmFormat: format,
                                        frameCapacity: AVAudioFrameCount(samples.count)),
          let channel = buffer.floatChannelData?[0] else { throw CuePlaybackError.unavailable }
    buffer.frameLength = AVAudioFrameCount(samples.count)
    samples.withUnsafeBufferPointer { source in
      channel.update(from: source.baseAddress!, count: samples.count)
    }
    let overlap = self.overlap
    overlap.scheduled()
    player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { _ in
      overlap.playedBack()
    }
  }

  func startMetronome(_ spec: MetronomeStreamSpec, sampleRate: Int) throws -> (Int64, Int64) {
    guard player != nil, let format = playerFormat, engine.isRunning else {
      throw CuePlaybackError.unavailable
    }
    guard Int(format.sampleRate) == sampleRate else { throw CuePlaybackError.unsupportedRate }
    stopMetronome()
    func bars(_ clicks: [Int]) throws -> AVAudioPCMBuffer {
      let frames = clicks.count * spec.framesPerBar
      guard let buffer = AVAudioPCMBuffer(pcmFormat: format,
                                          frameCapacity: AVAudioFrameCount(frames)),
            let channel = buffer.floatChannelData?[0] else { throw CuePlaybackError.unavailable }
      buffer.frameLength = AVAudioFrameCount(frames)
      channel.update(repeating: 0, count: frames)
      spec.render(clicks, into: UnsafeMutableBufferPointer(start: channel, count: frames))
      return buffer
    }
    let lead = spec.leadClicks.isEmpty ? nil : try bars(spec.leadClicks)
    let loop = try bars(spec.loopClicks)
    let node = AVAudioPlayerNode()
    engine.attach(node)
    engine.connect(node, to: engine.mainMixerNode, format: format)
    // "Now" comes from the engine's own render clock, the same host clock the
    // input tap stamps with; it trails real time by at most one I/O buffer,
    // well inside the lead-in. No mach_absolute_time (Required-Reason API).
    guard let rendered = engine.outputNode.lastRenderTime, rendered.isHostTimeValid else {
      engine.detach(node)
      throw CuePlaybackError.unavailable
    }
    // Buffers play without a gap, one after the other.
    if let lead { node.scheduleBuffer(lead, at: nil, options: [], completionHandler: nil) }
    node.scheduleBuffer(loop, at: nil, options: .loops, completionHandler: nil)
    let startHost = rendered.hostTime + AVAudioTime.hostTime(forSeconds: spec.leadInSeconds)
    node.play(at: AVAudioTime(hostTime: startHost))
    metronome = node
    let anchorUs = Int64(AVAudioTime.seconds(forHostTime: startHost) * 1_000_000)
    let latencyUs = Int64(sessionPolicy.outputLatencySeconds * 1_000_000)
    return (anchorUs, latencyUs)
  }

  func stopMetronome() {
    guard let node = metronome else { return }
    metronome = nil
    node.stop()
    engine.detach(node)
  }

  func stop() throws {
    // The pool lets go of what the calls below returned, so that `endAttempt`
    // drops the last reference and the engine is really gone after it.
    autoreleasepool {
      if tapInstalled {
        engine.inputNode.removeTap(onBus: 0)
        tapInstalled = false
      }
      stopMetronome()
      player?.stop()
      slot.held?.stop()
      if let node = player { engine.detach(node) }
      player = nil
    }
    playerFormat = nil
    slot.endAttempt()
    overlap.reset()
    try sessionPolicy.deactivateInput()
  }
}

enum CapturePhase: String {
  case clear, starting, running, closing, unconfirmedInFlight
  case unconfirmedQuiescent, releasedAwaitingExplicitRetry
}

typealias CaptureDeadlineScheduler = (TimeInterval, @escaping () -> Void) -> Void

/// A timeout discards one FlutterResult, never the process resource.
final class CaptureMethodReply {
  private var result: FlutterResult?
  init(
    result: @escaping FlutterResult,
    deadline: TimeInterval,
    scheduler: CaptureDeadlineScheduler,
    onTimeout: @escaping () -> Void
  ) {
    self.result = result
    scheduler(deadline) { [weak self] in
      guard let self = self, self.result != nil else { return }
      self.finish(FlutterError(code: "capture_close_unconfirmed", message: nil, details: nil))
      onTimeout()
    }
  }
  var isPending: Bool { result != nil }
  func finish(_ value: Any?) {
    guard let answer = result else { return }
    result = nil
    answer(value)
  }
}

/// One process owner survives a replacement implicit Flutter engine.
/// Mutable coordinator state and every Flutter callback are main-thread only.
final class AudioCaptureCoordinator {
  static let shared = AudioCaptureCoordinator(hardware: AVEngineCaptureHardware())

  weak var processArbiter: PracticeAudioArbiter?

  private let hardware: CaptureHardware
  private let worker = DispatchQueue(label: "com.yulalab.ostinato.capture.hardware")
  private let scheduler: CaptureDeadlineScheduler
  private let deadline: TimeInterval
  /// Opening the microphone can take several seconds, above all right after it
  /// was allowed; closing it keeps the short `deadline`.
  private let startDeadline: TimeInterval
  private let canCapture: () -> Bool
  private var phase: CapturePhase = .clear {
    didSet { if oldValue != phase { processArbiter?.captureTransition() } }
  }
  private var attemptId: String?
  private var attemptMode: PracticeAudioSessionMode = .recordOnly
  private var attemptRate = 0
  private var attemptRoute = unknownCaptureRoute
  private var fence: CaptureFence?
  private var startReply: CaptureMethodReply?
  private var stopReplies: [CaptureMethodReply] = []
  private var closeScheduled = false
  private var closeGeneration: UInt64 = 0
  private var uncertain = false
  private var tombstones = Set<String>()
  private var sink: FlutterEventSink?
  private var sinkAttemptId: String?
  private var observers: [NSObjectProtocol] = []

  init(
    hardware: CaptureHardware,
    deadline: TimeInterval = 2,
    startDeadline: TimeInterval = 8,
    scheduler: @escaping CaptureDeadlineScheduler = { delay, work in
      DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    },
    canCapture: @escaping () -> Bool = {
      UIApplication.shared.applicationState == .active &&
      AVAudioSession.sharedInstance().recordPermission == .granted
    }
  ) {
    self.hardware = hardware
    self.deadline = deadline
    self.startDeadline = startDeadline
    self.scheduler = scheduler
    self.canCapture = canCapture
    let center = NotificationCenter.default
    observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification,
                                        object: nil, queue: .main) { [weak self] note in
      // Session configuration during startup can itself change the route.
      // Only a route change after a published running state interrupts it.
      guard let self = self, self.phase == .running else { return }
      // The system posts from a thread of its own, so the notice of our own
      // category can arrive after that state.
      let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
      if reason == AVAudioSession.RouteChangeReason.categoryChange.rawValue,
         self.sameInputIsHeard() { return }
      self.interrupt("input_changed")
    })
    observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification,
                                        object: nil, queue: .main) { [weak self] note in
      guard let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
            type == AVAudioSession.InterruptionType.began.rawValue else { return }
      self?.interrupt("session_interrupted")
    })
    observers.append(center.addObserver(forName: UIApplication.willResignActiveNotification,
                                        object: nil, queue: .main) { [weak self] _ in
      self?.interrupt("foreground_lost")
    })
  }

  deinit { observers.forEach { NotificationCenter.default.removeObserver($0) } }

  /// The first input the system names after an unknown one is not a change;
  /// Dart waits for that name.
  private func sameInputIsHeard() -> Bool {
    guard let now = hardware.inputRoute else { return false }
    if attemptRoute == unknownCaptureRoute {
      attemptRoute = now
      if let id = attemptId { reportRoute(id: id) }
    }
    return now == attemptRoute
  }

  private func reportRoute(id: String) {
    guard sinkAttemptId == id else { return }
    sink?(["type": "routeChanged", "attemptId": id, "route": attemptRoute])
  }

  private func error(_ code: String) -> FlutterError {
    FlutterError(code: code, message: nil, details: nil)
  }
  private func valid(_ id: String) -> Bool {
    id.count == 32 && id.utf8.allSatisfy { byte in
      (48...57).contains(byte) || (97...102).contains(byte)
    }
  }

  func attachSink(_ newSink: @escaping FlutterEventSink, id: String) -> FlutterError? {
    guard valid(id) else { return error("bad_args") }
    let oldId = sinkAttemptId
    sink = newSink
    sinkAttemptId = id
    if let oldId = oldId, oldId != id { requestStop(id: oldId, result: nil) }
    if let activeId = attemptId, activeId != id { requestStop(id: activeId, result: nil) }
    return nil
  }

  func detachSink(id: String) {
    if sinkAttemptId == id { sink = nil; sinkAttemptId = nil }
    requestStop(id: id, result: nil)
  }

  func ready(id: String) -> Bool { valid(id) && sink != nil && sinkAttemptId == id }

  func closeState() -> [String: Any] {
    let inFlight = phase == .starting || phase == .closing || phase == .unconfirmedInFlight
    let released = phase == .clear || phase == .releasedAwaitingExplicitRetry
    let retry = phase == .unconfirmedQuiescent || phase == .releasedAwaitingExplicitRetry
    return [
      "phase": phase.rawValue,
      "attemptId": attemptId as Any? ?? NSNull(),
      "attemptInFlight": inFlight,
      "resourcesReleased": released,
      "requiresExplicitRetry": retry
    ]
  }

  var activeAttemptId: String? { attemptId }

  func start(
    id: String, rate: Int, result: @escaping FlutterResult,
    owner: PracticeAudioOwner? = nil, permit: [String: Any]? = nil,
    mode: PracticeAudioSessionMode = .recordOnly
  ) {
    guard valid(id) else { result(error("bad_args")); return }
    let duplexHardware = hardware as? DuplexCaptureHardware
    guard mode == .recordOnly || duplexHardware != nil else {
      result(error("playback_unavailable")); return
    }
    guard rate == 44100 || rate == 48000 else {
      result(error("unsupported_sample_rate")); return
    }
    guard ready(id: id), canCapture() else {
      result(error("not_foreground_or_permitted")); return
    }
    guard phase == .clear, !tombstones.contains(id) else {
      result(error("capture_close_unconfirmed")); return
    }
    if let arbiter = processArbiter,
       let rejected = arbiter.claimInputStart(owner: owner, attemptId: id, permit: permit) {
      result(rejected); return
    }
    attemptId = id
    attemptMode = mode
    attemptRate = rate
    phase = .starting
    uncertain = false
    closeScheduled = false
    let newFence = CaptureFence()
    fence = newFence
<<<<<<< HEAD
    NSLog("TUNERTRACE start asked")
    startReply = CaptureMethodReply(result: result, deadline: deadline,
=======
    startReply = CaptureMethodReply(result: result, deadline: startDeadline,
>>>>>>> 2738df24 (fix(audio): wait longer for a microphone that opens slowly)
                                    scheduler: scheduler) { [weak self] in
      guard let self = self, self.attemptId == id else { return }
      NSLog("TUNERTRACE start deadline passed")
      self.uncertain = true
      self.requestStop(id: id, result: nil)
      if self.closeScheduled { self.phase = .unconfirmedInFlight }
    }
    worker.async { [weak self] in
      guard let self = self else { return }
      let outcome: Result<String, Error>
      do {
        let deliver: (Data, Int, Int64, Bool?, @escaping () -> Void) -> Void = {
          [weak self] data, actualRate, stamp, playing, finish in
          DispatchQueue.main.async {
            defer { finish() }
            guard let self = self, self.attemptId == id,
                  self.phase == .running, !newFence.isCancelled,
                  self.sinkAttemptId == id else { return }
            var message: [String: Any] = ["type": "chunk", "attemptId": id,
                        "samples": FlutterStandardTypedData(float64: data),
                        "sampleRate": actualRate, "t": stamp]
            // Record-only chunks keep their exact legacy shape.
            if let playing = playing { message["playbackActive"] = playing }
            self.sink?(message)
          }
        }
        let route: String
        if mode == .playAndRecord, let duplex = duplexHardware {
          route = try duplex.start(rate: rate, mode: mode, fence: newFence) {
            data, actualRate, stamp, playing, finish in
            deliver(data, actualRate, stamp, playing, finish)
          }
        } else {
          route = try self.hardware.start(rate: rate, fence: newFence) {
            data, actualRate, stamp, finish in
            deliver(data, actualRate, stamp, nil, finish)
          }
        }
        outcome = .success(route)
      } catch { outcome = .failure(error) }
      DispatchQueue.main.async { [weak self] in self?.finishStart(id: id, outcome: outcome) }
    }
  }

  private func finishStart(id: String, outcome: Result<String, Error>) {
    NSLog("TUNERTRACE start finished %@ cancelled=%d current=%d", String(describing: outcome), fence?.isCancelled == true ? 1 : 0, attemptId == id ? 1 : 0)
    guard attemptId == id else { return }
    switch outcome {
    case .success(let route):
      if phase == .starting && fence?.isCancelled == false {
        attemptRoute = route
        phase = .running
        startReply?.finish(nil)
        reportRoute(id: id)
      } else {
        startReply?.finish(error("capture_start_cancelled"))
        requestStop(id: id, result: nil)
      }
    case .failure(let failure):
      let code: String
      if let hardwareError = failure as? CaptureHardwareError {
        code = hardwareError == .unsupportedRate
          ? "unsupported_sample_rate" : "capture_start_cancelled"
      } else {
        code = "setup_failed"
      }
      startReply?.finish(error(code))
      requestStop(id: id, result: nil)
    }
    startReply = nil
  }

  func requestStop(id: String, result: FlutterResult?, explicitRetry: Bool = false) {
    guard valid(id) else { result?(error("bad_args")); return }
    guard attemptId == id else {
      if phase == .clear {
        if explicitRetry {
          // A clear readback can follow a failed Dart stream teardown. Only
          // the already fenced ID may acknowledge that local latch.
          if tombstones.contains(id) { result?(nil) }
          else { result?(error("stale_capture_attempt")) }
        } else {
          // A direct stop may arrive before a queued start. Tombstone that ID
          // even though it has not yet allocated any hardware.
          tombstones.insert(id)
          result?(nil)
        }
      } else { result?(error("stale_capture_attempt")) }
      return
    }
    if phase == .releasedAwaitingExplicitRetry {
      if explicitRetry { clear(); result?(nil) }
      else { result?(error("capture_close_unconfirmed")) }
      return
    }
    if phase == .unconfirmedQuiescent {
      guard explicitRetry else { result?(error("capture_close_unconfirmed")); return }
      uncertain = false
    } else if explicitRetry && (phase == .starting || phase == .closing || phase == .unconfirmedInFlight) {
      result?(error("capture_close_in_flight"))
      return
    }
    tombstones.insert(id)
    fence?.cancel()
    if let result = result {
      let reply = CaptureMethodReply(result: result, deadline: deadline,
                                     scheduler: scheduler) { [weak self] in
        guard let self = self, self.attemptId == id else { return }
        self.uncertain = true
        if self.closeScheduled { self.phase = .unconfirmedInFlight }
      }
      stopReplies.append(reply)
    }
    if !closeScheduled {
      closeScheduled = true
      phase = uncertain ? .unconfirmedInFlight : .closing
      closeGeneration &+= 1
      let generation = closeGeneration
      // Lifecycle, EventChannel cancel and engine replacement have no
      // FlutterResult. Their hardware close still needs a bounded readback.
      scheduler(deadline) { [weak self] in
        guard let self = self, self.attemptId == id,
              self.closeScheduled, self.closeGeneration == generation else { return }
        self.uncertain = true
        self.phase = .unconfirmedInFlight
      }
      worker.async { [weak self] in
        guard let self = self else { return }
        let closeError: Error?
        do { try self.hardware.stop(); closeError = nil }
        catch { closeError = error }
        DispatchQueue.main.async { [weak self] in
          self?.finishClose(id: id, generation: generation, closeError: closeError)
        }
      }
    } else if uncertain {
      phase = .unconfirmedInFlight
    }
  }

  private func finishClose(id: String, generation: UInt64, closeError: Error?) {
    guard attemptId == id, closeScheduled, closeGeneration == generation else { return }
    closeScheduled = false
    closeGeneration &+= 1
    let replies = stopReplies
    stopReplies.removeAll()
    if closeError != nil {
      uncertain = true
      phase = .unconfirmedQuiescent
      replies.forEach { $0.finish(error("capture_close_unconfirmed")) }
    } else if uncertain {
      phase = .releasedAwaitingExplicitRetry
      replies.forEach { $0.finish(error("capture_close_unconfirmed")) }
    } else {
      clear()
      replies.forEach { $0.finish(nil) }
    }
  }

  /// Plays one short cue inside the caller's own running duplex attempt. The
  /// output graph belongs to the capture attempt, so close/fence/background
  /// paths that stop capture also stop playback.
  func playCue(id: String, samples: [Float], sampleRate: Int,
               result: @escaping FlutterResult) {
    guard valid(id), attemptId == id, phase == .running,
          let attemptFence = fence, !attemptFence.isCancelled,
          let duplex = hardware as? DuplexCaptureHardware else {
      result(error("playback_unavailable")); return
    }
    guard attemptMode == .playAndRecord else {
      result(error("playback_not_enabled")); return
    }
    guard sampleRate == attemptRate else {
      result(error("unsupported_sample_rate")); return
    }
    guard !samples.isEmpty, samples.count <= sampleRate * maxCueSeconds,
          samples.allSatisfy({ $0.isFinite && abs($0) <= 1 }) else {
      result(error("bad_args")); return
    }
    worker.async { [weak self] in
      var code: String?
      if attemptFence.isCancelled {
        code = "playback_unavailable"
      } else {
        do { try duplex.playCue(samples: samples, sampleRate: sampleRate) }
        catch CuePlaybackError.unsupportedRate { code = "unsupported_sample_rate" }
        catch { code = "playback_failed" }
      }
      DispatchQueue.main.async {
        guard let self = self else { return }
        if let code = code { result(self.error(code)) } else { result(nil) }
      }
    }
  }

  /// F2.2: starts (or replaces) the click stream inside the caller's own running
  /// duplex attempt and reports its anchor on the attempt's sink. Closing capture
  /// stops it through `hardware.stop()`.
  func startMetronome(id: String, spec: MetronomeStreamSpec, sampleRate: Int,
                      result: @escaping FlutterResult) {
    guard valid(id), attemptId == id, phase == .running,
          let attemptFence = fence, !attemptFence.isCancelled,
          let clicks = hardware as? MetronomeCaptureHardware else {
      result(error("playback_unavailable")); return
    }
    guard attemptMode == .playAndRecord else {
      result(error("playback_not_enabled")); return
    }
    guard sampleRate == attemptRate else {
      result(error("unsupported_sample_rate")); return
    }
    guard spec.isValid else { result(error("bad_args")); return }
    worker.async { [weak self] in
      var code: String?
      var anchor: (Int64, Int64)?
      if attemptFence.isCancelled {
        code = "playback_unavailable"
      } else {
        do { anchor = try clicks.startMetronome(spec, sampleRate: sampleRate) }
        catch CuePlaybackError.unsupportedRate { code = "unsupported_sample_rate" }
        catch { code = "playback_failed" }
      }
      DispatchQueue.main.async {
        guard let self = self else { return }
        if let code = code { result(self.error(code)); return }
        result(nil)
        guard let (anchorUs, latencyUs) = anchor, self.attemptId == id,
              self.phase == .running, self.sinkAttemptId == id else { return }
        self.sink?(["type": "metronomeAnchor", "attemptId": id, "anchorUs": anchorUs,
                    "sampleRate": sampleRate, "framesPerBeat": spec.framesPerBeat,
                    "outputLatencyUs": latencyUs])
      }
    }
  }

  func stopMetronome(id: String, result: @escaping FlutterResult) {
    guard valid(id), attemptId == id, phase == .running,
          let clicks = hardware as? MetronomeCaptureHardware else {
      result(nil); return
    }
    worker.async {
      clicks.stopMetronome()
      DispatchQueue.main.async { result(nil) }
    }
  }

  private func clear() {
    closeGeneration &+= 1
    attemptId = nil
    attemptMode = .recordOnly
    attemptRate = 0
    attemptRoute = unknownCaptureRoute
    fence = nil
    startReply = nil
    uncertain = false
    closeScheduled = false
    phase = .clear
  }

  private func interrupt(_ reason: String) {
    guard let id = attemptId,
          phase == .starting || phase == .running else { return }
    if sinkAttemptId == id {
      sink?(["type": "interrupted", "attemptId": id, "reason": reason])
    }
    requestStop(id: id, result: nil)
  }
}

/// A Flutter engine handler owns only its sink binding, never the hardware.
final class AudioCaptureStreamer: NSObject, FlutterStreamHandler {
  private let coordinator: AudioCaptureCoordinator
  private let arbiter: PracticeAudioArbiter?
  private let owner: PracticeAudioOwner?
  private var boundAttemptId: String?
  // EventChannel cancellation removes a sink, not this engine's authority to
  // close or explicitly retry a previously bound capture attempt.
  private var closeAuthorizedIds = Set<String>()
  private var retired = false

  init(
    coordinator: AudioCaptureCoordinator = .shared,
    arbiter: PracticeAudioArbiter? = nil,
    owner: PracticeAudioOwner? = nil
  ) {
    self.coordinator = coordinator
    self.arbiter = arbiter
    self.owner = owner
  }

  private func ownerIsCurrent() -> Bool {
    guard let arbiter = arbiter, let owner = owner else { return arbiter == nil }
    return arbiter.isCurrent(owner)
  }

  private func foreignCapture() -> Bool {
    guard let arbiter = arbiter, let owner = owner else { return false }
    return arbiter.captureIsForeign(to: owner)
  }

  /// AppDelegate calls this before publishing a replacement engine bridge.
  /// It fences the old sink and queues hardware cleanup synchronously.
  func retireForEngineReplacement() {
    assert(Thread.isMainThread)
    guard !retired else { return }
    retired = true
    let oldId = boundAttemptId
    boundAttemptId = nil
    closeAuthorizedIds.removeAll()
    if ownerIsCurrent(), let oldId = oldId { coordinator.detachSink(id: oldId) }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if retired {
      if call.method == "ready" { result(false) }
      else { result(FlutterError(code: "capture_unavailable", message: nil, details: nil)) }
      return
    }
    guard ownerIsCurrent() else {
      result(FlutterError(code: "stale_audio_owner", message: nil, details: nil)); return
    }
    if foreignCapture() {
      result(FlutterError(code: "capture_foreign_owner", message: nil, details: nil)); return
    }
    switch call.method {
    case "closeState": result(coordinator.closeState())
    case "ready":
      let id = (call.arguments as? [String: Any])?["attemptId"] as? String
      result(id.map { coordinator.ready(id: $0) } ?? false)
    case "start":
      guard let args = call.arguments as? [String: Any],
            let id = args["attemptId"] as? String,
            let rate = args["sampleRate"] as? Int,
            let mode = PracticeAudioSessionMode(wire: args["sessionMode"]) else {
        result(FlutterError(code: "bad_args", message: nil, details: nil)); return
      }
      var permit: [String: Any]?
      if arbiter != nil {
        let ownerKeys: Set<String> = ["ownerToken", "engineGeneration", "contextGeneration"]
        let startKeys = ownerKeys.union(["attemptId", "sampleRate"])
        let leasedKeys = startKeys.union(["leaseId", "leaseGeneration"])
        // `sessionMode` is orthogonal to the claim/lease key sets.
        let keys = Set(args.keys).subtracting(["sessionMode"])
        guard keys == startKeys || keys == leasedKeys else {
          result(FlutterError(code: "bad_args", message: nil, details: nil)); return
        }
        permit = args.filter { ownerKeys.contains($0.key) ||
          (keys == leasedKeys && ($0.key == "leaseId" || $0.key == "leaseGeneration")) }
      }
      coordinator.start(id: id, rate: rate, result: result, owner: owner, permit: permit,
                        mode: mode)
    case "playCue":
      guard let args = call.arguments as? [String: Any], args.count == 3,
            let id = args["attemptId"] as? String,
            let typed = args["samples"] as? FlutterStandardTypedData,
            typed.type == .float64,
            let rate = args["sampleRate"] as? Int else {
        result(FlutterError(code: "bad_args", message: nil, details: nil)); return
      }
      guard boundAttemptId == id else {
        result(FlutterError(code: "playback_unavailable", message: nil, details: nil)); return
      }
      let samples: [Float] = typed.data.withUnsafeBytes { raw in
        raw.bindMemory(to: Double.self).map { Float($0) }
      }
      coordinator.playCue(id: id, samples: samples, sampleRate: rate, result: result)
    case "startMetronome":
      guard let args = call.arguments as? [String: Any],
            args.count == (args["loopClicks"] == nil ? 7 : 9),
            let id = args["attemptId"] as? String,
            let rate = args["sampleRate"] as? Int,
            let framesPerBeat = args["framesPerBeat"] as? Int,
            let beatsPerBar = args["beatsPerBar"] as? Int,
            let accent = args["accent"] as? FlutterStandardTypedData, accent.type == .float64,
            let beat = args["beat"] as? FlutterStandardTypedData, beat.type == .float64,
            let leadInMs = args["leadInMs"] as? Int else {
        result(FlutterError(code: "bad_args", message: nil, details: nil)); return
      }
      guard boundAttemptId == id else {
        result(FlutterError(code: "playback_unavailable", message: nil, details: nil)); return
      }
      func floats(_ typed: FlutterStandardTypedData) -> [Float] {
        typed.data.withUnsafeBytes { raw in raw.bindMemory(to: Double.self).map { Float($0) } }
      }
      var spec = MetronomeStreamSpec(framesPerBeat: framesPerBeat, beatsPerBar: beatsPerBar,
                                     accent: floats(accent), beat: floats(beat),
                                     leadInSeconds: Double(leadInMs) / 1000)
      // Only a line in 6/8 and the like says which clicks its bars carry.
      if args["loopClicks"] != nil {
        guard let lead = args["leadClicks"] as? FlutterStandardTypedData, lead.type == .int32,
              let loop = args["loopClicks"] as? FlutterStandardTypedData, loop.type == .int32 else {
          result(FlutterError(code: "bad_args", message: nil, details: nil)); return
        }
        func ints(_ typed: FlutterStandardTypedData) -> [Int] {
          // A few values may sit in `Data` itself, on any byte.
          typed.data.withUnsafeBytes { raw in
            stride(from: 0, to: raw.count - 3, by: 4).map {
              Int(raw.loadUnaligned(fromByteOffset: $0, as: Int32.self))
            }
          }
        }
        spec.leadClicks = ints(lead)
        spec.loopClicks = ints(loop)
      }
      coordinator.startMetronome(id: id, spec: spec, sampleRate: rate, result: result)
    case "stopMetronome":
      guard let id = (call.arguments as? [String: Any])?["attemptId"] as? String else {
        result(FlutterError(code: "bad_args", message: nil, details: nil)); return
      }
      guard boundAttemptId == id else { result(nil); return }
      coordinator.stopMetronome(id: id, result: result)
    case "stop":
      guard let id = (call.arguments as? [String: Any])?["attemptId"] as? String else {
        result(FlutterError(code: "bad_args", message: nil, details: nil)); return
      }
      if arbiter != nil && !closeAuthorizedIds.contains(id) {
        result(FlutterError(code: "capture_foreign_owner", message: nil, details: nil)); return
      }
      coordinator.requestStop(id: id, result: result)
    case "retryStop":
      guard let id = (call.arguments as? [String: Any])?["attemptId"] as? String else {
        result(FlutterError(code: "bad_args", message: nil, details: nil)); return
      }
      if arbiter != nil && !closeAuthorizedIds.contains(id) {
        result(FlutterError(code: "capture_foreign_owner", message: nil, details: nil)); return
      }
      coordinator.requestStop(id: id, result: result, explicitRetry: true)
    default: result(FlutterMethodNotImplemented)
    }
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    guard !retired else {
      return FlutterError(code: "capture_unavailable", message: nil, details: nil)
    }
    guard ownerIsCurrent() else {
      return FlutterError(code: "stale_audio_owner", message: nil, details: nil)
    }
    guard !foreignCapture() else {
      return FlutterError(code: "capture_foreign_owner", message: nil, details: nil)
    }
    guard let id = (arguments as? [String: Any])?["attemptId"] as? String else {
      return FlutterError(code: "bad_args", message: nil, details: nil)
    }
    if let previous = boundAttemptId, previous != id {
      coordinator.detachSink(id: previous)
    }
    if let failure = coordinator.attachSink(events, id: id) { return failure }
    boundAttemptId = id
    closeAuthorizedIds.insert(id)
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    if retired { return nil }
    guard ownerIsCurrent() else { boundAttemptId = nil; return nil }
    // Flutter's implicit cancel before a replacement listen passes nil. Use
    // the handler's old sink ID, not the coordinator's current attempt ID.
    guard let id = boundAttemptId else { return nil }
    if let supplied = (arguments as? [String: Any])?["attemptId"] as? String,
       supplied != id { return nil }
    boundAttemptId = nil
    coordinator.detachSink(id: id)
    return nil
  }
}

/// The same synchronous retirement path is used by AppDelegate and fake tests.
final class AudioCaptureHandlerSlot {
  private(set) var current: AudioCaptureStreamer?

  func install(_ next: AudioCaptureStreamer) {
    assert(Thread.isMainThread)
    current?.retireForEngineReplacement()
    current = next
  }
}
