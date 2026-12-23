import AVFoundation
import CoreMIDI
import Flutter
import XCTest
@testable import Runner

/// O2-161: `MidiInput` against the real CoreMIDI of the simulator, with a source the test makes itself.
final class MidiInputTests: XCTestCase {
  private let keyboard = VirtualKeyboard()
  private let center = NotificationCenter()
  private var input: MidiInput!
  private var log: [[String: Any]] = []

  override func tearDown() {
    input?.detach()
    input = nil
    keyboard.unplug()
    super.tearDown()
  }

  private func start(includeVirtual: Bool = true) {
    input = MidiInput(includeVirtual: includeVirtual, center: center)
    XCTAssertNil(input.onListen(withArguments: nil) { [weak self] event in
      if let event = event as? [String: Any] { self?.log.append(event) } else { XCTFail("\(event ?? "nil")") }
    })
  }

  private func plug() { XCTAssertEqual(keyboard.plug(), noErr) }

  private func types() -> [String] { log.compactMap { $0["type"] as? String } }

  /// Ids of the virtual keyboard in the order they were announced; other sources of the Mac do not count.
  private func ids() -> [String] {
    log.filter { $0["type"] as? String == "connected" && ($0["name"] as? String)?.contains("Virtual Keyboard") == true }
      .compactMap { $0["id"] as? String }
  }

  private func bytes(_ id: String) -> [[UInt8]] {
    log.filter { $0["type"] as? String == "bytes" && $0["id"] as? String == id }
      .compactMap { ($0["bytes"] as? FlutterStandardTypedData).map { [UInt8]($0.data) } }
  }

  private func isLost(_ id: String) -> Bool {
    log.contains { $0["type"] as? String == "lost" && $0["id"] as? String == id }
  }

  private func wait(_ what: String, _ condition: @escaping () -> Bool) {
    let done = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
    XCTAssertEqual(XCTWaiter().wait(for: [done], timeout: 10), .completed, what)
  }

  private func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.5)) }

  func testNotesArriveInOrderWithTheirOwnTime() {
    plug()
    start()
    wait("connected") { self.ids().count == 1 }
    let from = CACurrentMediaTime() - 1
    var sent: [[UInt8]] = []
    for i in 0..<50 {
      let note = UInt8(40 + i)
      XCTAssertEqual(keyboard.send(0x2090_0050 | UInt32(note) << 8,
                                   at: AVAudioTime.hostTime(forSeconds: from + Double(i) * 0.01)), noErr)
      XCTAssertEqual(keyboard.send(0x2080_0000 | UInt32(note) << 8,
                                   at: AVAudioTime.hostTime(forSeconds: from + Double(i) * 0.01 + 0.005)), noErr)
      sent += [[0x90, note, 0x50], [0x80, note, 0]]
    }
    wait("100 messages") { self.bytes(self.ids()[0]).count >= 100 }
    XCTAssertEqual(bytes(ids()[0]), sent)
    let times = log.filter { $0["type"] as? String == "bytes" && $0["id"] as? String == ids()[0] }.compactMap { $0["timeUs"] as? Int64 }
    XCTAssertEqual(times.count, 100)
    for (i, time) in times.enumerated() {
      XCTAssertEqual(Double(time), (from + Double(i) * 0.005) * 1_000_000, accuracy: 100)
    }
  }

  func testPulledSourceIsLostAndTheNextOneIsNew() {
    start()
    settle()
    XCTAssertEqual(ids(), [])
    plug()
    wait("connected") { self.ids().count == 1 }
    XCTAssertEqual(keyboard.send(0x2090_3c50, at: 0), noErr)
    wait("note on") { self.bytes(self.ids()[0]).count == 1 }
    keyboard.unplug()
    wait("lost") { self.isLost(self.ids()[0]) }
    plug()
    wait("connected again") { self.ids().count == 2 }
    XCTAssertNotEqual(ids()[0], ids()[1])
    XCTAssertEqual(keyboard.send(0x2090_3e50, at: 0), noErr)
    wait("plays again") { self.bytes(self.ids()[1]) == [[0x90, 0x3e, 0x50]] }
  }

  func testSourceThatGoesOfflineIsLost() {
    plug()
    start()
    wait("connected") { self.ids().count == 1 }
    XCTAssertEqual(MIDIObjectSetIntegerProperty(keyboard.source, kMIDIPropertyOffline, 1), noErr)
    wait("lost") { self.isLost(self.ids()[0]) }
  }

  func testBackgroundClosesAndReturnConnectsAgain() {
    plug()
    start()
    wait("connected") { self.ids().count == 1 }
    center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
    XCTAssertEqual(types().last, "suspended")
    let count = log.count
    XCTAssertEqual(keyboard.send(0x2090_3c50, at: 0), noErr)
    settle()
    XCTAssertEqual(log.count, count)
    center.post(name: UIApplication.willEnterForegroundNotification, object: nil)
    XCTAssertEqual(ids().count, 2)
    XCTAssertEqual(types().filter { $0 == "ready" }.count, 2)
    XCTAssertEqual(keyboard.send(0x2090_3e50, at: 0), noErr)
    wait("plays again") { self.bytes(self.ids()[1]) == [[0x90, 0x3e, 0x50]] }
  }

  func testListeningWhileHiddenWaitsForTheReturn() {
    plug()
    input = MidiInput(includeVirtual: true, center: center)
    center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
    XCTAssertNil(input.onListen(withArguments: nil) { [weak self] event in
      if let event = event as? [String: Any] { self?.log.append(event) }
    })
    settle()
    XCTAssertEqual(types(), ["suspended"])
    center.post(name: UIApplication.willEnterForegroundNotification, object: nil)
    wait("connected") { self.ids().count == 1 }
  }

  func testClockComesFourTimesASecondAtMostAndHidesNoNote() {
    plug()
    start()
    wait("connected") { self.ids().count == 1 }
    let from = CACurrentMediaTime() - 1
    let sent: [(Double, UInt32)] = [
      (0, 0x10f8_0000), (0.02, 0x10f8_0000), (0.04, 0x2090_3c50), (0.06, 0x10f8_0000), (0.28, 0x10f8_0000),
      (0.30, 0x10f8_0000), (0.50, 0x10f8_0000), (0.52, 0x2080_3c00),
    ]
    for (at, word) in sent {
      XCTAssertEqual(keyboard.send(word, at: AVAudioTime.hostTime(forSeconds: from + at)), noErr)
    }
    // The clocks at 0, 0.30 (0.26 after the note) and no other.
    wait("release") { self.bytes(self.ids()[0]).last == [0x80, 0x3c, 0] }
    XCTAssertEqual(bytes(ids()[0]), [[0xf8], [0x90, 0x3c, 0x50], [0xf8], [0x80, 0x3c, 0]])
  }

  func testCancelEndsEverything() {
    plug()
    start()
    wait("connected") { self.ids().count == 1 }
    XCTAssertNil(input.onCancel(withArguments: nil))
    let count = log.count
    XCTAssertEqual(keyboard.send(0x2090_3c50, at: 0), noErr)
    center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
    settle()
    XCTAssertEqual(log.count, count)
  }

  func testSourcesOfAppsAreNotReadOutsideDebugBuilds() {
    plug()
    start(includeVirtual: false)
    settle()
    XCTAssertEqual(types().first, "ready")
    XCTAssertEqual(ids(), [])
  }

  func testOnlyKeyMessagesAreKept() {
    var list = MIDIEventList()
    var packet = MIDIEventListInit(&list, ._1_0)
    // Padding, clock, active sensing, system exclusive (its second word looks like a note), program
    // change, note.
    let words: [UInt32] = [0x0000_0000, 0x10f8_0000, 0x10fe_0000, 0x3006_2090, 0x2090_3c50, 0x20c1_0500, 0x2091_3c50]
    packet = MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, packet, 0, words.count, words)
    let future = AVAudioTime.hostTime(forSeconds: CACurrentMediaTime() + 60)
    _ = MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, packet, future, 1, [0x2080_3c00])
    let before = MidiInput.nowUs()
    let messages = MidiInput.messages(in: &list)
    XCTAssertEqual(messages.map(\.bytes), [[0xf8], [0xfe], [0xf8], [0xc1, 5], [0x91, 0x3c, 0x50], [0x80, 0x3c, 0]])
    XCTAssertTrue(messages.allSatisfy { $0.timeUs >= before && $0.timeUs <= MidiInput.nowUs() })
  }
}
