import AVFoundation
import CoreMIDI
import Flutter
import XCTest
@testable import Runner

/// A MIDI system without hardware; from 100 on a source counts as Bluetooth. It hands over real `MIDIEventList`s, on a thread of its own like
/// CoreMIDI does. iOS lets this app make no virtual source (-10844), so no test here proves: the way of
/// the bytes from a source into `received`, the notice that a source came or went, the reading of a
/// source's properties, and the second try with a new client.
final class FakeMidiSystem: MidiSystem {
  var names: [MIDIEndpointRef: String] = [:]
  var openStatus = noErr
  var connectStatus = noErr
  private(set) var opens = 0
  private(set) var isOpen = false
  private(set) var numbers: [MIDIEndpointRef: Int] = [:]
  private var changed: (() -> Void)?
  private var received: ((UnsafePointer<MIDIEventList>, Int) -> Void)?
  private let thread = DispatchQueue(label: "midi")

  func open(changed: @escaping () -> Void,
            received: @escaping (UnsafePointer<MIDIEventList>, Int) -> Void) -> OSStatus {
    guard openStatus == noErr else { return openStatus }
    opens += 1
    isOpen = true
    self.changed = changed
    self.received = received
    return noErr
  }

  /// Keeps `received`: a block that already runs may still come after the end.
  func close() {
    isOpen = false
    changed = nil
    numbers = [:]
  }

  func sources() -> [MIDIEndpointRef] { names.keys.sorted() }
  func name(_ source: MIDIEndpointRef) -> String { names[source] ?? "" }
  func isBluetooth(_ source: MIDIEndpointRef) -> Bool { source >= 100 }

  func connect(_ source: MIDIEndpointRef, number: Int) -> OSStatus {
    if connectStatus == noErr { numbers[source] = number }
    return connectStatus
  }

  func disconnect(_ source: MIDIEndpointRef) { numbers[source] = nil }

  func plug(_ source: MIDIEndpointRef = 7) {
    names[source] = "Keys \(source)"
    changed?()
  }

  func unplug(_ source: MIDIEndpointRef = 7) {
    names[source] = nil
    changed?()
  }

  /// One MIDI 1.0 message as a Universal MIDI Packet.
  func send(_ word: UInt32, at time: MIDITimeStamp = 0, number: Int) {
    let received = self.received
    thread.async {
      var list = MIDIEventList()
      let first = MIDIEventListInit(&list, ._1_0)
      _ = MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, first, time, 1, [word])
      received?(&list, number)
    }
  }

  /// Everything sent so far now waits for the main thread.
  func flush() { thread.sync {} }
}

/// O2-161: `MidiInput` from the CoreMIDI block to the events Dart gets.
final class MidiInputTests: XCTestCase {
  private let system = FakeMidiSystem()
  private let center = NotificationCenter()
  private var input: MidiInput!
  private var log: [[String: Any]] = []

  override func tearDown() {
    input?.detach()
    input = nil
    super.tearDown()
  }

  private func listen(_ midi: MidiSystem? = nil) {
    input = MidiInput(system: midi ?? system, center: center)
    listenAgain()
  }

  private func listenAgain() {
    XCTAssertNil(input.onListen(withArguments: nil) { [weak self] event in
      if let event = event as? [String: Any] {
        self?.log.append(event)
      } else {
        self?.log.append(["type": "error \((event as? FlutterError)?.code ?? "")"])
      }
    })
  }

  private func leave() { center.post(name: UIApplication.didEnterBackgroundNotification, object: nil) }
  private func comeBack() { center.post(name: UIApplication.willEnterForegroundNotification, object: nil) }

  /// Runs what already waits for the main thread.
  private func runMain() {
    system.flush()
    let done = expectation(description: "main")
    DispatchQueue.main.async { done.fulfill() }
    wait(for: [done], timeout: 30)
  }

  private func types() -> [String] { log.compactMap { $0["type"] as? String } }

  private func ids(_ type: String = "connected") -> [String] {
    log.filter { $0["type"] as? String == type }.compactMap { $0["id"] as? String }
  }

  private func bytes(_ id: String) -> [[UInt8]] {
    log.filter { $0["type"] as? String == "bytes" && $0["id"] as? String == id }
      .compactMap { ($0["bytes"] as? FlutterStandardTypedData).map { [UInt8]($0.data) } }
  }

  func testNotesArriveInOrderWithTheirOwnTime() {
    system.plug()
    listen()
    XCTAssertEqual(types(), ["ready", "connected"])
    XCTAssertEqual(log.last?["name"] as? String, "Keys 7")
    let from = CACurrentMediaTime() - 1
    var sent: [[UInt8]] = []
    for i in 0..<50 {
      let note = UInt8(40 + i)
      let at = from + Double(i) * 0.01
      system.send(0x2090_0050 | UInt32(note) << 8, at: AVAudioTime.hostTime(forSeconds: at), number: 1)
      system.send(0x2080_0000 | UInt32(note) << 8, at: AVAudioTime.hostTime(forSeconds: at + 0.005), number: 1)
      sent += [[0x90, note, 0x50], [0x80, note, 0]]
    }
    runMain()
    XCTAssertEqual(bytes("1"), sent)
    let times = log.compactMap { $0["type"] as? String == "bytes" ? $0["timeUs"] as? Int64 : nil }
    XCTAssertEqual(times.count, 100)
    for (i, time) in times.enumerated() {
      XCTAssertEqual(Double(time), (from + Double(i) * 0.005) * 1_000_000, accuracy: 100)
    }
  }

  func testPulledSourceIsLostAndTheNextOneIsNew() {
    listen()
    XCTAssertEqual(types(), ["ready"])
    system.plug()
    system.plug(8)
    XCTAssertEqual(ids(), ["1", "2"])
    system.send(0x2090_3c50, number: 1)
    runMain()
    system.send(0x2090_3d50, number: 1)
    system.flush()  // Still waits for the main thread when the cable goes.
    system.unplug()
    runMain()
    XCTAssertEqual(bytes("1"), [[0x90, 0x3c, 0x50]])
    XCTAssertEqual(ids("lost"), ["1"])
    XCTAssertEqual(Array(system.numbers.keys), [8])
    system.plug()
    XCTAssertEqual(ids(), ["1", "2", "3"])
    system.send(0x2080_3c00, number: 1)
    system.send(0x2090_3e50, number: 3)
    runMain()
    XCTAssertEqual(bytes("1").count, 1)
    XCTAssertEqual(bytes("3"), [[0x90, 0x3e, 0x50]])
  }

  func testRefusedSourceIsLostAndARefusingSystemIsAnError() {
    system.connectStatus = kMIDIUnknownError
    system.plug()
    listen()
    XCTAssertEqual(types(), ["ready", "connected", "lost"])
    system.connectStatus = noErr
    system.plug()
    XCTAssertEqual(ids(), ["1", "2"])
    log = []
    system.openStatus = kMIDIServerStartErr
    listenAgain()
    XCTAssertEqual(types(), ["error midi_unavailable"])
    system.openStatus = noErr
    listenAgain()
    XCTAssertEqual(types().suffix(2), ["ready", "connected"])
  }

  func testBackgroundClosesAndReturnConnectsAgain() {
    system.plug()
    listen()
    system.send(0x2090_3c50, number: 1)
    system.flush()  // Waits for the main thread; must not arrive after the suspension.
    leave()
    runMain()
    XCTAssertEqual(types(), ["ready", "connected", "suspended"])
    XCTAssertFalse(system.isOpen)
    comeBack()
    XCTAssertEqual(types().suffix(2), ["ready", "connected"])
    XCTAssertEqual(ids(), ["1", "2"])
    system.send(0x2090_3e50, number: 2)
    runMain()
    XCTAssertEqual(bytes("2"), [[0x90, 0x3e, 0x50]])
  }

  func testListeningWhileHiddenWaitsForTheReturn() {
    system.plug()
    input = MidiInput(system: system, center: center)
    leave()
    listenAgain()
    XCTAssertEqual(types(), ["suspended"])
    XCTAssertEqual(system.opens, 0)
    comeBack()
    XCTAssertEqual(types(), ["suspended", "ready", "connected"])
  }

  func testClockComesFourTimesASecondAtMostAndHidesNoNote() {
    system.plug()
    listen()
    let from = CACurrentMediaTime() - 1
    let sent: [(Double, UInt32)] = [
      (0, 0x10f8_0000), (0.02, 0x10f8_0000), (0.04, 0x2090_3c50), (0.06, 0x10f8_0000), (0.28, 0x10f8_0000),
      (0.30, 0x10f8_0000), (0.50, 0x10f8_0000), (0.52, 0x2080_3c00),
    ]
    for (at, word) in sent { system.send(word, at: AVAudioTime.hostTime(forSeconds: from + at), number: 1) }
    runMain()
    // The clocks at 0 and 0.30 (0.26 after the note) and no other.
    XCTAssertEqual(bytes("1"), [[0xf8], [0x90, 0x3c, 0x50], [0xf8], [0x80, 0x3c, 0]])
  }

  func testCancelEndsEverything() {
    system.plug()
    listen()
    system.send(0x2090_3c50, number: 1)
    system.flush()
    XCTAssertNil(input.onCancel(withArguments: nil))
    runMain()
    leave()
    XCTAssertEqual(types(), ["ready", "connected"])
    XCTAssertFalse(system.isOpen)
  }

  func testWhichSourcesAreKeyboards() {
    func counts(offline: Bool = false, isVirtual: Bool = false, debug: Bool = false, _ driver: String) -> Bool {
      CoreMidiSystem.isKeyboard(offline: offline, isVirtual: isVirtual, includeVirtual: debug, driver: driver)
    }
    XCTAssertTrue(counts("com.apple.AppleMIDIUSBDriver"))
    XCTAssertTrue(counts(""))
    XCTAssertFalse(counts(offline: true, "com.apple.AppleMIDIUSBDriver"))
    XCTAssertTrue(counts("com.apple.AppleMIDIBluetoothDriver"))
    XCTAssertTrue(CoreMidiSystem.isBluetooth(driver: "com.apple.AppleMIDIBluetoothDriver"))
    XCTAssertFalse(CoreMidiSystem.isBluetooth(driver: "com.apple.AppleMIDIUSBDriver"))
    XCTAssertFalse(counts("com.apple.AppleMIDIRTPDriver"))
    XCTAssertFalse(counts(isVirtual: true, ""))
    XCTAssertTrue(counts(isVirtual: true, debug: true, ""))
    XCTAssertFalse(counts(offline: true, isVirtual: true, debug: true, ""))
  }

  /// The real CoreMIDI: client and port open, close and open again.
  func testRealSystemOpensClosesAndOpensAgain() {
    let real = CoreMidiSystem(includeVirtual: false)
    listen(real)
    XCTAssertEqual(types().first, "ready")
    XCTAssertNotEqual(real.port, 0)
    XCTAssertNil(input.onCancel(withArguments: nil))
    XCTAssertEqual(real.port, 0)
    log = []
    listenAgain()
    XCTAssertEqual(types().first, "ready")
    XCTAssertNotEqual(real.port, 0)
    XCTAssertFalse(types().contains { $0.hasPrefix("error") })
  }

  func testOnlyKeyMessagesAreKept() {
    var list = MIDIEventList()
    var packet = MIDIEventListInit(&list, ._1_0)
    // Padding, clock, active sensing, system exclusive (its second word looks like a note), program
    // change, note.
    let words: [UInt32] = [
      0x0000_0000, 0x10f8_0000, 0x10fe_0000, 0x3006_2090, 0x2090_3c50, 0x20c1_0500, 0x2091_3c50,
    ]
    packet = MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, packet, 0, words.count, words)
    let future = AVAudioTime.hostTime(forSeconds: CACurrentMediaTime() + 60)
    _ = MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, packet, future, 1, [0x2080_3c00])
    let before = MidiInput.nowUs()
    let messages = MidiInput.messages(in: &list)
    XCTAssertEqual(messages.map(\.bytes), [[0xf8], [0xfe], [0xf8], [0xc1, 5], [0x91, 0x3c, 0x50], [0x80, 0x3c, 0]])
    XCTAssertTrue(messages.allSatisfy { $0.timeUs >= before && $0.timeUs <= MidiInput.nowUs() })
  }
}
