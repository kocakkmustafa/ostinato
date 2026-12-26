import AVFoundation
import Flutter
import XCTest
@testable import Runner

/// Hardware that starts at once and says which input it hears.
private final class RouteFakeHardware: CaptureHardware {
  private let lock = NSLock()
  private let startRoute: String
  private var heard: String?
  private var stops = 0
  private var chunk: ((Data, Int, Int64, @escaping () -> Void) -> Void)?

  init(startRoute: String = "ios:BuiltInMic") {
    self.startRoute = startRoute
    heard = "ios:BuiltInMic"
  }

  var inputRoute: String? {
    get { lock.lock(); defer { lock.unlock() }; return heard }
    set { lock.lock(); heard = newValue; lock.unlock() }
  }
  var stopCalls: Int { lock.lock(); defer { lock.unlock() }; return stops }

  func start(rate: Int, fence: CaptureFence,
             onChunk: @escaping (Data, Int, Int64, @escaping () -> Void) -> Void) throws -> String {
    lock.lock(); chunk = onChunk; lock.unlock()
    return startRoute
  }

  func stop() throws { lock.lock(); stops += 1; lock.unlock() }

  func emitChunk() {
    lock.lock(); let send = chunk; lock.unlock()
    send?(Data(repeating: 0, count: 8), 48000, 1) {}
  }
}

/// O2-116: which route notices end a running recording.
final class CaptureRouteReasonTests: XCTestCase {
  private let id = String(repeating: "a", count: 32)

  private final class Recording {
    let hardware: RouteFakeHardware
    let coordinator: AudioCaptureCoordinator
    var events: [[String: Any]] = []
    init(_ hardware: RouteFakeHardware) {
      self.hardware = hardware
      coordinator = AudioCaptureCoordinator(hardware: hardware, deadline: 1, canCapture: { true })
    }
    var phase: String? { coordinator.closeState()["phase"] as? String }
    var endings: [String] {
      events.filter { $0["type"] as? String == "interrupted" }
        .map { $0["reason"] as? String ?? "" }
    }
  }

  private func running(_ hardware: RouteFakeHardware = RouteFakeHardware()) -> Recording {
    let recording = Recording(hardware)
    XCTAssertNil(recording.coordinator.attachSink({ [weak recording] event in
      if let map = event as? [String: Any] { recording?.events.append(map) }
    }, id: id))
    let started = expectation(description: "started")
    recording.coordinator.start(id: id, rate: 48000, result: { answer in
      XCTAssertNil(answer)
      started.fulfill()
    })
    wait(for: [started], timeout: 2)
    XCTAssertEqual(recording.phase, "running")
    return recording
  }

  /// The system posts from a thread of its own; the wait ends after the main
  /// queue has handled the notice.
  private func post(_ userInfo: [AnyHashable: Any]?) {
    let handled = expectation(description: "notice handled")
    DispatchQueue.global().async {
      NotificationCenter.default.post(name: AVAudioSession.routeChangeNotification,
                                      object: nil, userInfo: userInfo)
      OperationQueue.main.addOperation { handled.fulfill() }
    }
    wait(for: [handled], timeout: 2)
  }

  private func post(_ reason: AVAudioSession.RouteChangeReason) {
    post([AVAudioSessionRouteChangeReasonKey: reason.rawValue])
  }

  private func expectEndedOnce(_ recording: Recording, _ what: String) {
    let closed = expectation(description: "closed: \(what)")
    func poll() {
      if recording.phase == "clear" { closed.fulfill() }
      else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.01, execute: poll) }
    }
    poll()
    wait(for: [closed], timeout: 2)
    XCTAssertEqual(recording.endings, ["input_changed"], what)
    XCTAssertEqual(recording.hardware.stopCalls, 1, what)
  }

  func testNoticeOfTheOwnStartKeepsTheRecording() {
    // "Unknown": the input was not reported yet when the start came back. Its
    // name is told once, when the system gives it.
    for (route, told) in [("ios:BuiltInMic", 0), ("ios:Unknown", 1)] {
      let recording = running(RouteFakeHardware(startRoute: route))
      let before = recording.events.count
      post(.categoryChange)
      post(.categoryChange)
      XCTAssertEqual(recording.phase, "running", route)
      let news = recording.events.dropFirst(before)
      XCTAssertEqual(news.map { $0["type"] as? String },
                     Array(repeating: "routeChanged", count: told), route)
      XCTAssertEqual(news.map { $0["route"] as? String },
                     Array(repeating: "ios:BuiltInMic", count: told), route)
      XCTAssertEqual(recording.hardware.stopCalls, 0, route)

      let drained = expectation(description: "chunk delivered")
      recording.hardware.emitChunk()
      DispatchQueue.main.async { drained.fulfill() }
      wait(for: [drained], timeout: 2)
      XCTAssertEqual(recording.events.last?["type"] as? String, "chunk", route)
    }
  }

  func testRemovedDeviceEndsTheRecordingOnce() {
    let recording = running()
    post(.oldDeviceUnavailable)
    post(.oldDeviceUnavailable)
    expectEndedOnce(recording, "removed")
  }

  func testNewDeviceAndEveryOtherReasonEndTheRecording() {
    let reasons: [AVAudioSession.RouteChangeReason] = [
      .newDeviceAvailable, .override, .wakeFromSleep, .noSuitableRouteForCategory,
      .routeConfigurationChange, .unknown
    ]
    for reason in reasons {
      let recording = running()
      post(reason)
      expectEndedOnce(recording, "reason \(reason.rawValue)")
    }
  }

  func testNoticeWithoutAReasonEndsTheRecording() {
    let notices: [[AnyHashable: Any]?] = [
      nil, [:], [AVAudioSessionRouteChangeReasonKey: "categoryChange"]
    ]
    for userInfo in notices {
      let recording = running()
      post(userInfo)
      expectEndedOnce(recording, "no reason")
    }
  }

  func testOwnReasonWithAnotherInputOrNoneEndsTheRecording() {
    for (start, now) in [("ios:BuiltInMic", "ios:HeadsetMicrophone"), ("ios:BuiltInMic", nil),
                         ("ios:Unknown", nil)] as [(String, String?)] {
      let recording = running(RouteFakeHardware(startRoute: start))
      recording.hardware.inputRoute = now
      post(.categoryChange)
      expectEndedOnce(recording, "\(start) to \(now ?? "none")")
    }
  }
}
