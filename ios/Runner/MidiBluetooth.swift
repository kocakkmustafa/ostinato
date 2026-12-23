import CoreAudioKit
import CoreBluetooth
import CoreMIDI
import Flutter
import UIKit

/// The part of CoreBluetooth `MidiBluetooth` needs. Main thread only.
protocol BluetoothCentral: AnyObject {
  var authorization: CBManagerAuthorization { get }
  /// `.unknown` until `open` was called and the system has answered.
  var state: CBManagerState { get }
  var stateChanged: (() -> Void)? { get set }
  /// A connection asked for with `connect` broke or could not be made.
  var dropped: (() -> Void)? { get set }
  /// Shows the system's permission question when it was never answered.
  func open()
  /// The MIDI keyboards the phone is connected with now, by whichever app.
  func connected() -> Set<UUID>
  /// Waits for one of `connected` without a limit and hands it to CoreMIDI.
  func connect(_ keyboard: UUID)
  func disconnectAll()
}

/// O2-162: the iOS half of `lib/app/midi/midi_bluetooth_port.dart`. The search and the list are the
/// system's own (CoreAudioKit); a keyboard connected there shows up among the sources of CoreMIDI, and
/// its notes come through `MidiInput`.
///
/// iOS does not promise to connect a lost keyboard again. So while `MidiInput` works, the keyboards that
/// were connected when the list was closed are asked for (iOS 16 and later). They are remembered
/// until the app ends; after that, and on iOS 15, the person opens the list again. Main thread only.
final class MidiBluetooth {
  static let channel = "com.yulalab.ostinato/midi_bluetooth"

  private let central: BluetoothCentral
  private let list: BluetoothList
  private let onMain: (TimeInterval, @escaping () -> Void) -> Void
  private var asking: FlutterResult?
  private var asked = 0
  private var choosing: (result: FlutterResult, before: Set<UUID>)?
  private var known: Set<UUID> = []
  private var running = false
  private var retrying = false

  init(central: BluetoothCentral, list: BluetoothList,
       onMain: @escaping (TimeInterval, @escaping () -> Void) -> Void = { delay, work in
         DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
       }) {
    self.central = central
    self.list = list
    self.onMain = onMain
    central.stateChanged = { [weak self] in self?.answerAccess() }
    central.dropped = { [weak self] in self?.lost() }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "requestAccess":
      asking?(Self.noAnswer)
      asking = result
      asked += 1
      central.open()
      answerAccess()
      limitAsking(asked, decided: central.authorization != .notDetermined)
    case "choose":
      endChoosing()
      choosing = (result, central.connected())
      // In the list the person may also disconnect a keyboard; nothing here may work against that.
      central.disconnectAll()
      if !list.show(closed: { [weak self] in self?.endChoosing() }) { endChoosing() }
    case "cancelChoose":
      list.hide()
      endChoosing()
      result(nil)
    case "pairedCount":
      result(0)
    case "forgetPaired":
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static var noAnswer: FlutterError {
    FlutterError(code: "midi_bluetooth", message: "CoreBluetooth gave no state", details: nil)
  }

  /// While the person reads the question there is no limit; after it the system gets 5 s at least.
  private func limitAsking(_ number: Int, decided: Bool) {
    onMain(5) { [weak self] in
      guard let self = self, self.asked == number, let asking = self.asking else { return }
      if decided {
        self.asking = nil
        asking(Self.noAnswer)
      } else {
        self.limitAsking(number, decided: self.central.authorization != .notDetermined)
      }
    }
  }

  private func answerAccess() {
    guard let asking = asking else { return }
    let answer: String
    switch (central.authorization, central.state) {
    case (.denied, _), (.restricted, _): answer = "blocked"
    case (.notDetermined, _), (_, .unknown), (_, .resetting): return
    case (_, .poweredOn): answer = "ready"
    case (_, .poweredOff): answer = "off"
    case (_, .unauthorized): answer = "blocked"
    default: answer = "unsupported"
    }
    self.asking = nil
    asking(answer)
  }

  private func endChoosing() {
    guard let (result, before) = choosing else { return }
    choosing = nil
    let now = central.connected()
    // One that was only out of reach stays known; one disconnected in the list is left alone.
    known = known.subtracting(before).union(now)
    hold()
    result(!now.subtracting(before).isEmpty)
  }

  // MARK: Staying connected, called by `MidiInput`

  func start() {
    running = true
    hold()
  }

  func stop() {
    running = false
    central.disconnectAll()
  }

  /// A pause, so that a keyboard that refuses again and again does not keep the phone busy.
  func lost() {
    guard !retrying else { return }
    retrying = true
    onMain(1) { [weak self] in
      self?.retrying = false
      self?.hold()
    }
  }

  private func hold() {
    guard running, choosing == nil else { return }
    known.forEach(central.connect)
  }
}

/// `BluetoothCentral` over CoreBluetooth.
final class CoreBluetoothCentral: NSObject, BluetoothCentral, CBCentralManagerDelegate {
  /// MIDI over Bluetooth Low Energy: the service every such keyboard offers.
  private static let midi = CBUUID(string: "03B80E5A-EDE8-4B33-A751-6CE34EC4C700")

  private var manager: CBCentralManager?
  private var peripherals: [UUID: CBPeripheral] = [:]
  private var wanted: Set<UUID> = []

  var stateChanged: (() -> Void)?
  var dropped: (() -> Void)?
  var authorization: CBManagerAuthorization { CBCentralManager.authorization }
  var state: CBManagerState { manager?.state ?? .unknown }

  func open() {
    guard manager == nil else { return }
    // The app's own text says that Bluetooth is off; no second message from the system.
    manager = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
  }

  func connected() -> Set<UUID> {
    guard let manager = manager, manager.state == .poweredOn else { return [] }
    let now = manager.retrieveConnectedPeripherals(withServices: [Self.midi])
    now.forEach { peripherals[$0.identifier] = $0 }
    return Set(now.map(\.identifier))
  }

  func connect(_ keyboard: UUID) {
    guard #available(iOS 16.0, *), let manager = manager, manager.state == .poweredOn,
          let peripheral = peripherals[keyboard]
            ?? manager.retrievePeripherals(withIdentifiers: [keyboard]).first else { return }
    peripherals[keyboard] = peripheral
    wanted.insert(keyboard)
    manager.connect(peripheral)
  }

  /// CoreMIDI holds its own connection; only the app's own ones end here.
  func disconnectAll() {
    wanted.compactMap { peripherals[$0] }.forEach { manager?.cancelPeripheralConnection($0) }
    wanted = []
  }

  func centralManagerDidUpdateState(_ central: CBCentralManager) {
    if central.state != .poweredOn && central.state != .poweredOff {
      // Below "off" the system declares every peripheral object invalid.
      peripherals = [:]
      wanted = []
    }
    stateChanged?()
    // Bluetooth was off and is on again: every connection has to be asked for anew.
    if central.state == .poweredOn { dropped?() }
  }

  func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
    guard #available(iOS 16.0, *), wanted.contains(peripheral.identifier) else { return }
    MIDIBluetoothDriverActivateAllConnections()
  }

  func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
    if wanted.contains(peripheral.identifier) { dropped?() }
  }

  func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
    if wanted.contains(peripheral.identifier) { dropped?() }
  }
}

/// The page where the person connects a keyboard.
protocol BluetoothList: AnyObject {
  /// False when it cannot be shown now. `closed` comes once, after the page is gone.
  func show(closed: @escaping () -> Void) -> Bool
  func hide()
}

/// The system's own page, with its own words in the language of the phone.
final class SystemBluetoothList: NSObject, BluetoothList, UIAdaptivePresentationControllerDelegate {
  private weak var page: UIViewController?
  private var closed: (() -> Void)?

  func show(closed: @escaping () -> Void) -> Bool {
    let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows).first(where: \.isKeyWindow)
    guard page == nil, var top = window?.rootViewController else { return false }
    while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
    let list = CABTMIDICentralViewController()
    list.navigationItem.rightBarButtonItem =
      UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(hide))
    let page = UINavigationController(rootViewController: list)
    page.presentationController?.delegate = self
    top.present(page, animated: true)
    // UIKit refuses without an answer, for example while another page is going away.
    guard top.presentedViewController === page else { return false }
    self.page = page
    self.closed = closed
    return true
  }

  @objc func hide() {
    page?.dismiss(animated: true) { [weak self] in self?.finish() }
  }

  /// Swiped away.
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { finish() }

  private func finish() {
    let closed = self.closed
    self.closed = nil
    page = nil
    closed?()
  }
}
