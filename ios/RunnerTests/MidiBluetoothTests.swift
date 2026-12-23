import CoreBluetooth
import Flutter
import XCTest
@testable import Runner

/// Bluetooth without a radio. No test here proves the system's question, its list or a real connection.
private final class FakeCentral: BluetoothCentral {
  var authorization = CBManagerAuthorization.notDetermined
  var state = CBManagerState.unknown
  var stateChanged: (() -> Void)?
  var dropped: (() -> Void)?
  var present: Set<UUID> = []
  private(set) var opens = 0
  private(set) var asked: [UUID] = []
  private(set) var releases = 0

  func open() { opens += 1 }
  func connected() -> Set<UUID> { present }
  func connect(_ keyboard: UUID) { asked.append(keyboard) }
  func disconnectAll() { releases += 1 }

  func answer(_ authorization: CBManagerAuthorization, _ state: CBManagerState) {
    self.authorization = authorization
    self.state = state
    stateChanged?()
  }
}

private final class FakeList: BluetoothList {
  var canShow = true
  var closed: (() -> Void)?
  private(set) var hides = 0
  func show(closed: @escaping () -> Void) -> Bool {
    if canShow { self.closed = closed }
    return canShow
  }
  func hide() { hides += 1 }
}

/// O2-162: `MidiBluetooth` from the calls of Dart to CoreBluetooth and back.
final class MidiBluetoothTests: XCTestCase {
  private let central = FakeCentral()
  private let list = FakeList()
  private var waiting: [() -> Void] = []
  private lazy var bluetooth = MidiBluetooth(central: central, list: list) { [unowned self] _, work in
    self.waiting.append(work)
  }
  private var answers: [String] = []
  private let first = UUID()
  private let second = UUID()

  private func call(_ method: String) {
    bluetooth.handle(FlutterMethodCall(methodName: method, arguments: nil)) { [unowned self] value in
      self.answers.append((value as? FlutterError)?.code ?? value.map { "\($0)" } ?? "nil")
    }
  }

  private func passTime() {
    let due = waiting
    waiting = []
    due.forEach { $0() }
  }

  func testNothingIsOpenedBeforeDartAsks() {
    bluetooth.start()
    call("pairedCount")
    XCTAssertEqual(central.opens, 0)
    XCTAssertEqual(answers, ["0"])
  }

  func testTheQuestionIsWaitedForAndEveryStateHasItsAnswer() {
    call("requestAccess")
    central.answer(.notDetermined, .unauthorized)
    passTime()
    XCTAssertEqual(answers, [])
    central.answer(.allowedAlways, .unknown)
    XCTAssertEqual(answers, [])
    central.answer(.allowedAlways, .poweredOn)
    XCTAssertEqual(answers, ["ready"])
    let states: [(CBManagerAuthorization, CBManagerState, String)] = [
      (.allowedAlways, .poweredOff, "off"), (.allowedAlways, .unsupported, "unsupported"),
      (.denied, .unauthorized, "blocked"), (.restricted, .unauthorized, "blocked"),
      (.allowedAlways, .poweredOn, "ready"),
    ]
    for (authorization, state, expected) in states {
      central.answer(authorization, state)
      call("requestAccess")
      XCTAssertEqual(answers.last, expected)
    }
    central.answer(.allowedAlways, .poweredOff)
    XCTAssertEqual(answers.count, 6)
  }

  func testASystemWithoutAnAnswerIsAnErrorAfterAWhile() {
    central.authorization = .allowedAlways
    call("requestAccess")
    passTime()
    XCTAssertEqual(answers, ["midi_bluetooth"])
  }

  func testTheTimeForTheAnswerStartsAfterTheQuestion() {
    call("requestAccess")
    passTime()
    central.answer(.allowedAlways, .unknown)
    passTime()
    XCTAssertEqual(answers, [])
    passTime()
    XCTAssertEqual(answers, ["midi_bluetooth"])
    // The time of a question before does not end the next one.
    call("requestAccess")
    central.answer(.allowedAlways, .poweredOn)
    central.answer(.allowedAlways, .unknown)
    call("requestAccess")
    waiting.removeFirst()()
    XCTAssertEqual(answers, ["midi_bluetooth", "ready"])
  }

  func testAKeyboardOutOfReachStaysKnownWhenAnotherIsAdded() {
    central.present = [first]
    call("choose")
    list.closed?()
    central.present = []
    call("choose")
    central.present = [second]
    list.closed?()
    bluetooth.start()
    XCTAssertEqual(Set(central.asked), [first, second])
  }

  func testChoosingIsTrueOnlyForANewKeyboard() {
    call("choose")
    XCTAssertEqual(answers, [])
    central.present = [first]
    list.closed?()
    call("choose")
    list.closed?()
    list.canShow = false
    call("choose")
    XCTAssertEqual(answers, ["true", "false", "false"])
    list.canShow = true
    call("choose")
    call("cancelChoose")
    XCTAssertEqual(answers.suffix(2), ["false", "nil"])
    XCTAssertEqual(list.hides, 1)
  }

  func testLostKeyboardsAreAskedForAgainOnlyWhileTheInputWorks() {
    central.present = [first, second]
    call("choose")
    list.closed?()
    XCTAssertEqual(central.asked, [])
    bluetooth.start()
    XCTAssertEqual(Set(central.asked), [first, second])
    central.dropped?()
    XCTAssertEqual(central.asked.count, 2)
    passTime()
    XCTAssertEqual(central.asked.count, 4)
    bluetooth.lost()
    bluetooth.stop()
    passTime()
    XCTAssertEqual(central.asked.count, 4)
  }

  func testAKeyboardDisconnectedInTheListIsLeftAlone() {
    central.present = [first, second]
    call("choose")
    list.closed?()
    bluetooth.start()
    let asked = central.asked.count
    call("choose")
    bluetooth.lost()
    passTime()
    XCTAssertEqual(central.asked.count, asked)
    central.present = [second]
    list.closed?()
    bluetooth.lost()
    passTime()
    XCTAssertEqual(Array(central.asked.dropFirst(asked)), [second, second])
  }

  func testMidiInputReadsBluetoothOnlyWhenDartAsksForIt() {
    let system = FakeMidiSystem()
    system.names = [7: "Cable", 100: "Radio"]
    central.present = [first]
    call("choose")
    list.closed?()
    let input = MidiInput(system: system, keyboards: bluetooth, center: NotificationCenter())
    var log: [String] = []
    func listen(_ arguments: Any?) {
      log = []
      XCTAssertNil(input.onListen(withArguments: arguments) { event in
        let event = event as? [String: Any]
        log.append([event?["type"], event?["name"], event?["bluetooth"]].compactMap { $0.map { "\($0)" } }
          .joined(separator: " "))
      })
    }
    listen(nil)
    XCTAssertEqual(log, ["ready", "connected Cable false"])
    listen(["bluetooth": false])
    XCTAssertEqual(log, ["ready", "connected Cable false"])
    XCTAssertEqual(central.asked, [])
    listen(["bluetooth": true])
    XCTAssertEqual(log, ["ready", "connected Cable false", "connected Radio true"])
    XCTAssertEqual(central.asked, [first])
    system.unplug(7)
    passTime()
    XCTAssertEqual(central.asked, [first])
    system.unplug(100)
    XCTAssertEqual(log.suffix(2), ["lost", "lost"])
    passTime()
    XCTAssertEqual(central.asked, [first, first])
    input.detach()
  }
}
