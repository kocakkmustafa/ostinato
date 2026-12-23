import AVFoundation
import CoreMIDI
import Flutter
import UIKit

/// The part of CoreMIDI `MidiInput` needs. Main thread only, except `received`.
protocol MidiSystem: AnyObject {
  /// `changed` comes on the main thread. `received` comes on CoreMIDI's own thread, in order, with the
  /// number the source was connected with.
  func open(changed: @escaping () -> Void,
            received: @escaping (UnsafePointer<MIDIEventList>, Int) -> Void) -> OSStatus
  func close()
  /// The keyboards the app reads, as they are now.
  func sources() -> [MIDIEndpointRef]
  func name(_ source: MIDIEndpointRef) -> String
  func isBluetooth(_ source: MIDIEndpointRef) -> Bool
  func connect(_ source: MIDIEndpointRef, number: Int) -> OSStatus
  func disconnect(_ source: MIDIEndpointRef)
}

/// O2-161: the iOS half of `lib/app/midi/`. It works only while Dart listens AND the app is not in the
/// background; otherwise no keyboard is connected. It gives no meaning to the bytes; Dart releases held
/// notes when a source is lost or the input is suspended. Main thread only, except the bytes.
final class MidiInput: NSObject, FlutterStreamHandler {
  static let channel = "com.yulalab.ostinato/midi_input"

  private struct Source {
    let endpoint: MIDIEndpointRef
    let id: String
    let bluetooth: Bool
    var lastSentUs = Int64.min / 2
  }

  private let system: MidiSystem
  /// Used only while Dart listens with Bluetooth switched on (O2-162).
  private let keyboards: MidiBluetooth?
  private var bluetooth = false
  private var sink: FlutterEventSink?
  private var visible: Bool
  /// Changes with every begin and end; a block of an older run is ignored.
  private var run = 0
  private var running = false
  private var sources: [Source] = []
  private var connections = 0
  private let center: NotificationCenter
  private var observers: [NSObjectProtocol] = []

  init(system: MidiSystem, keyboards: MidiBluetooth? = nil, center: NotificationCenter = .default) {
    self.system = system
    self.keyboards = keyboards
    self.center = center
    visible = UIApplication.shared.applicationState != .background
    super.init()
    observers = [
      center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil,
                         queue: .main) { [weak self] _ in self?.setVisible(false) },
      center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil,
                         queue: .main) { [weak self] _ in self?.setVisible(true) },
    ]
  }

  deinit {
    observers.forEach { center.removeObserver($0) }
    system.close()
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    end()
    sink = events
    bluetooth = (arguments as? [String: Any])?["bluetooth"] as? Bool ?? false
    if visible { begin() } else { sink?(["type": "suspended", "timeUs": Self.nowUs()]) }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    detach()
    return nil
  }

  /// The engine goes away or Dart stopped listening.
  func detach() {
    end()
    sink = nil
  }

  private func setVisible(_ value: Bool) {
    guard visible != value else { return }
    visible = value
    guard sink != nil else { return }
    if value {
      begin()
    } else if running {
      end()
      sink?(["type": "suspended", "timeUs": Self.nowUs()])
    }
  }

  private func begin() {
    run += 1
    let current = run
    let status = system.open(changed: { [weak self] in self?.scan() }, received: { [weak self] list, number in
      let messages = Self.messages(in: list)
      guard !messages.isEmpty else { return }
      DispatchQueue.main.async { self?.receive(messages, connection: number, run: current) }
    })
    guard status == noErr else {
      sink?(FlutterError(code: "midi_unavailable", message: "CoreMIDI \(status)", details: nil))
      return
    }
    running = true
    sink?(["type": "ready"])
    if bluetooth { keyboards?.start() }
    scan()
  }

  private func end() {
    guard running else { return }
    running = false
    run += 1
    system.close()
    sources = []
    keyboards?.stop()
  }

  /// Compares what is connected now with what was; called for every change CoreMIDI reports.
  private func scan() {
    guard running else { return }
    let present = system.sources().filter { bluetooth || !system.isBluetooth($0) }
    for source in sources where !present.contains(source.endpoint) {
      system.disconnect(source.endpoint)
      sources.removeAll { $0.id == source.id }
      sink?(["type": "lost", "id": source.id, "timeUs": Self.nowUs()])
      if source.bluetooth { keyboards?.lost() }
    }
    for endpoint in present where !sources.contains(where: { $0.endpoint == endpoint }) {
      connections += 1
      let source = Source(endpoint: endpoint, id: String(connections), bluetooth: system.isBluetooth(endpoint))
      // Announced before connecting, so that the first bytes already have an owner.
      sources.append(source)
      sink?(["type": "connected", "id": source.id, "name": system.name(endpoint), "bluetooth": source.bluetooth])
      if system.connect(endpoint, number: connections) != noErr {
        sources.removeLast()
        sink?(["type": "lost", "id": source.id, "timeUs": Self.nowUs()])
      }
    }
  }

  private func receive(_ messages: [Message], connection: Int, run: Int) {
    let id = String(connection)
    guard run == self.run, let index = sources.firstIndex(where: { $0.id == id }) else { return }
    for message in messages {
      // Timing clock may come 50 times a second; a few are enough to show that the keyboard is alive.
      if message.bytes == [Self.alive], message.timeUs - sources[index].lastSentUs < 250_000 { continue }
      sources[index].lastSentUs = message.timeUs
      sink?(["type": "bytes", "id": id, "timeUs": message.timeUs,
             "bytes": FlutterStandardTypedData(bytes: Data(message.bytes))])
    }
  }

  // MARK: Reading

  struct Message: Equatable {
    let timeUs: Int64
    let bytes: [UInt8]
  }

  /// Timing clock. Stands here for every message that says nothing about keys.
  private static let alive: UInt8 = 0xF8

  /// Channel messages, "active sensing" and "system reset" as MIDI 1.0 bytes. Of the rest only the
  /// fact that the keyboard said something is kept.
  static func messages(in list: UnsafePointer<MIDIEventList>) -> [Message] {
    let now = nowUs()
    var found: [Message] = []
    for packet in list.unsafeSequence() {
      // 0 means "now". A time in the future cannot have been heard yet.
      let stamp = packet.pointee.timeStamp
      let timeUs = stamp == 0 ? now : min(now, Int64(AVAudioTime.seconds(forHostTime: stamp) * 1_000_000))
      let words = Array(packet.words())
      var i = 0
      while i < words.count {
        if let bytes = midi1Bytes(words[i]) { found.append(Message(timeUs: timeUs, bytes: bytes)) }
        i += wordCount(words[i])
      }
    }
    return found
  }

  /// Length of a Universal MIDI Packet by its message type (MIDIMessages.h).
  private static func wordCount(_ first: UInt32) -> Int {
    switch first >> 28 {
    case 0x3, 0x4, 0x8, 0x9, 0xA: return 2
    case 0xB, 0xC: return 3
    case 0x5, 0xD, 0xE, 0xF: return 4
    default: return 1
    }
  }

  private static func midi1Bytes(_ word: UInt32) -> [UInt8]? {
    let status = UInt8(truncatingIfNeeded: word >> 16)
    switch word >> 28 {
    case 0x0:
      return nil  // Not from the keyboard: padding and the system's own times.
    case 0x1:
      return [status == 0xFE || status == 0xFF ? status : alive]
    case 0x2:
      let data = [UInt8(truncatingIfNeeded: word >> 8), UInt8(truncatingIfNeeded: word)]
      return [status] + (0xC0..<0xE0 ~= status ? data.prefix(1) : data[...])
    default:
      return [alive]
    }
  }

  /// The host clock, the same one MIDI and microphone frames are stamped with.
  static func nowUs() -> Int64 { Int64(CACurrentMediaTime() * 1_000_000) }
}

/// `MidiSystem` over CoreMIDI. Bluetooth keyboards are listed too; `MidiInput` reads them only when Dart
/// asks for it (O2-162). Network sessions are not used, and sources made by apps are read in debug
/// builds only (the virtual keyboard).
final class CoreMidiSystem: MidiSystem {
  /// One client for the whole process, never disposed: after an app's last client the MIDI server may
  /// end, and then no new client can be made (MIDIServices.h, MIDIClientDispose).
  private static var client = MIDIClientRef()
  private static let all = NSHashTable<CoreMidiSystem>.weakObjects()

  private let includeVirtual: Bool
  private(set) var port = MIDIPortRef()
  private var changed: (() -> Void)?

  init(includeVirtual: Bool) { self.includeVirtual = includeVirtual }

  func open(changed: @escaping () -> Void,
            received: @escaping (UnsafePointer<MIDIEventList>, Int) -> Void) -> OSStatus {
    close()
    Self.all.add(self)
    var status = openPort(received)
    if status != noErr {
      // The client may belong to a MIDI server that is gone: once more with a new one.
      Self.client = 0
      status = openPort(received)
    }
    if status == noErr { self.changed = changed }
    return status
  }

  private func openPort(_ received: @escaping (UnsafePointer<MIDIEventList>, Int) -> Void) -> OSStatus {
    if Self.client == 0 {
      // Which thread this block runs on is not documented; the main queue decides.
      let status = MIDIClientCreateWithBlock("Ostinato" as CFString, &Self.client) { _ in
        DispatchQueue.main.async { Self.all.allObjects.forEach { $0.changed?() } }
      }
      guard status == noErr else { return status }
    }
    return MIDIInputPortCreateWithProtocol(Self.client, "Keys" as CFString, ._1_0, &port) { list, refCon in
      received(list, Int(bitPattern: refCon))
    }
  }

  func close() {
    changed = nil
    if port != 0 { MIDIPortDispose(port) }
    port = 0
  }

  func sources() -> [MIDIEndpointRef] {
    (0..<MIDIGetNumberOfSources()).map(MIDIGetSource).filter { source in
      guard source != 0 else { return false }
      var offline: Int32 = 0
      MIDIObjectGetIntegerProperty(source, kMIDIPropertyOffline, &offline)
      // Virtual sources have no entity (MIDIServices.h).
      var entity = MIDIEntityRef()
      let isVirtual = MIDIEndpointGetEntity(source, &entity) != noErr || entity == 0
      return Self.isKeyboard(offline: offline != 0, isVirtual: isVirtual, includeVirtual: includeVirtual,
                             driver: Self.text(source, kMIDIPropertyDriverOwner))
    }
  }

  /// Apple does not document the driver names. An unknown one counts as a cable.
  static func isKeyboard(offline: Bool, isVirtual: Bool, includeVirtual: Bool, driver: String) -> Bool {
    if offline { return false }
    if isVirtual { return includeVirtual }
    return !driver.contains("RTP")
  }

  static func isBluetooth(driver: String) -> Bool { driver.contains("Bluetooth") }

  func isBluetooth(_ source: MIDIEndpointRef) -> Bool {
    Self.isBluetooth(driver: Self.text(source, kMIDIPropertyDriverOwner))
  }

  func name(_ source: MIDIEndpointRef) -> String { Self.text(source, kMIDIPropertyDisplayName) }

  func connect(_ source: MIDIEndpointRef, number: Int) -> OSStatus {
    MIDIPortConnectSource(port, source, UnsafeMutableRawPointer(bitPattern: number))
  }

  func disconnect(_ source: MIDIEndpointRef) { MIDIPortDisconnectSource(port, source) }

  private static func text(_ object: MIDIObjectRef, _ property: CFString) -> String {
    var value: Unmanaged<CFString>?
    guard MIDIObjectGetStringProperty(object, property, &value) == noErr else { return "" }
    return value.map { $0.takeRetainedValue() as String } ?? ""
  }
}

#if DEBUG
/// O2-161, DEBUG BUILDS ONLY: a keyboard without hardware. The system offers it as a MIDI source, so
/// `MidiInput` hears it the way it hears a real one. Used by `tool/midi_keyboard_probe.dart`.
/// iOS refuses `plug` with -10844 (kMIDINotPermitted) in this app. The likely reason is the missing
/// background mode "audio", which the shipped app must not get for this; the probe's header says more.
final class VirtualKeyboard {
  static let channel = "com.yulalab.ostinato/debug_virtual_keyboard"
  private var client = MIDIClientRef()
  private(set) var source = MIDIEndpointRef()

  deinit { if client != 0 { MIDIClientDispose(client) } }

  @discardableResult
  func plug() -> OSStatus {
    guard source == 0 else { return noErr }
    if client == 0 {
      let status = MIDIClientCreateWithBlock("Virtual Keyboard" as CFString, &client, nil)
      guard status == noErr else { return status }
    }
    return MIDISourceCreateWithProtocol(client, "Virtual Keyboard" as CFString, ._1_0, &source)
  }

  @discardableResult
  func unplug() -> OSStatus {
    defer { source = 0 }
    return source == 0 ? noErr : MIDIEndpointDispose(source)
  }

  /// `word` is one MIDI 1.0 message as a Universal MIDI Packet.
  func send(_ word: UInt32, at time: MIDITimeStamp) -> OSStatus {
    var list = MIDIEventList()
    let first = MIDIEventListInit(&list, ._1_0)
    _ = MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, first, time, 1, [word])
    return MIDIReceivedEventList(source, &list)
  }

  /// One three-byte channel message. Answers with its time stamp in microseconds.
  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let status: OSStatus
    switch call.method {
    case "plug": status = plug()
    case "unplug": status = unplug()
    case "send":
      guard let bytes = (call.arguments as? [String: Any])?["bytes"] as? FlutterStandardTypedData,
            bytes.data.count == 3 else {
        result(FlutterError(code: "bad_args", message: nil, details: nil))
        return
      }
      let now = CACurrentMediaTime()
      let word = bytes.data.reduce(UInt32(0x20)) { $0 << 8 | UInt32($1) }
      status = send(word, at: AVAudioTime.hostTime(forSeconds: now))
      if status == noErr {
        result(Int64(now * 1_000_000))
        return
      }
    default:
      result(FlutterMethodNotImplemented)
      return
    }
    result(status == noErr ? nil : FlutterError(code: "midi", message: "CoreMIDI \(status)", details: nil))
  }
}
#endif
