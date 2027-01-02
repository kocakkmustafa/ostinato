import AVFoundation
import Flutter
import UIKit
import video_player_avfoundation

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let audioCaptureSlot = AudioCaptureHandlerSlot()
  private var audioMethods: FlutterMethodChannel?
  private var audioEvents: FlutterEventChannel?
  private var practiceAudioMethods: FlutterMethodChannel?
  private var audioEnvironmentMethods: FlutterMethodChannel?
  private var sensitiveScreenMethods: FlutterMethodChannel?
  private let sensitiveCover = SensitiveScreenCover()
  private var transparencySetting: TransparencySetting?
  private let speech = SpeechChannel()
  private var midiInput: MidiInput?
#if DEBUG
  private let virtualKeyboard = VirtualKeyboard()
#endif

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    DeviceOnlyFolders.keepOutOfBackup()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    let arbiter = PracticeAudioArbiter.shared
    let messenger = engineBridge.applicationRegistrar.messenger()
    // The process owner revokes the old bridge and fences input before either
    // new MethodChannel can receive a Dart call.
    let owner = arbiter.replaceEngine(engineIdentity: messenger as AnyObject)
    let capture = AudioCaptureStreamer(coordinator: arbiter.coordinator,
                                       arbiter: arbiter, owner: owner)
    audioCaptureSlot.install(capture)
    audioMethods?.setMethodCallHandler(nil)
    audioEvents?.setStreamHandler(nil)
    practiceAudioMethods?.setMethodCallHandler(nil)
    audioEnvironmentMethods?.setMethodCallHandler(nil)
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Bind only the plugin published by this exact implicit engine. A missing
    // plugin or rejected install leaves native video creation denied.
    let registry = engineBridge.pluginRegistry
    var rebindBridge: (() -> Bool)?
    if let plugin = registry.valuePublished(byPlugin: "VideoPlayerPlugin") as? VideoPlayerPlugin {
      let videoBridge = OstinatoVideoPermitBridge(arbiter: arbiter, owner: owner,
                                                   plugin: plugin)
      if !plugin.installVideoPermitBridge(videoBridge) {
        NSLog("OstinatoVideoPermit: iOS bridge installation rejected")
      }
      // Reuse this exact next bridge for lost-reply retries. Neither a stale
      // handler nor a replacement published plugin can use this owner's port.
      rebindBridge = { [weak plugin] in
        guard let plugin = plugin, arbiter.isCurrent(owner),
              (registry.valuePublished(byPlugin: "VideoPlayerPlugin") as? VideoPlayerPlugin) === plugin else { return false }
        let ready = plugin.rebindVideoPermitBridge(messenger: messenger, to: videoBridge)
        return ready && arbiter.isCurrent(owner) &&
          (registry.valuePublished(byPlugin: "VideoPlayerPlugin") as? VideoPlayerPlugin) === plugin
      }
    } else {
      NSLog("OstinatoVideoPermit: iOS plugin unavailable")
    }
    let practice = PracticeAudioArbiterHandler(arbiter: arbiter, owner: owner,
                                               rebindBridge: rebindBridge)
    audioMethods = FlutterMethodChannel(name: "com.yulalab.ostinato/audio_capture", binaryMessenger: messenger)
    audioEvents = FlutterEventChannel(name: "com.yulalab.ostinato/audio_capture/events", binaryMessenger: messenger)
    practiceAudioMethods = FlutterMethodChannel(name: "com.yulalab.ostinato/practice_audio_v1",
                                                binaryMessenger: messenger)
    audioMethods?.setMethodCallHandler { [weak capture] call, result in
      guard let capture = capture else { result(FlutterError(code: "capture_unavailable", message: nil, details: nil)); return }
      capture.handle(call, result: result)
    }
    audioEvents?.setStreamHandler(capture)
    practiceAudioMethods?.setMethodCallHandler { call, result in
      practice.handle(call, result: result)
    }
    // F4.2 setup wizard: read-only route + Mic Mode report. It changes no
    // session setting and asks for no permission.
    audioEnvironmentMethods = FlutterMethodChannel(name: "com.yulalab.ostinato/audio_environment",
                                                   binaryMessenger: messenger)
    audioEnvironmentMethods?.setMethodCallHandler { call, result in
      guard call.method == "read" else { result(FlutterMethodNotImplemented); return }
      result(AudioEnvironmentReport.read())
    }
    // OST-203: counted "sensitive screen" flag; the cover itself is
    // SensitiveScreenCover below (scene notifications). Stores nothing, asks
    // for no permission. A (re)created engine starts with the flag off: Dart
    // re-sends its counted state on the next 0→1 transition.
    sensitiveScreenMethods?.setMethodCallHandler(nil)
    sensitiveCover.active = false
    sensitiveScreenMethods = FlutterMethodChannel(name: "ostinato/sensitive_screen",
                                                  binaryMessenger: messenger)
    let cover = sensitiveCover
    sensitiveScreenMethods?.setMethodCallHandler { call, result in
      guard call.method == "setActive" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let active = call.arguments as? Bool else {
        result(FlutterError(code: "bad_args", message: "setActive expects a bool", details: nil))
        return
      }
      cover.active = active
      result(nil)
    }
    // O2-080: a new engine asks again; the old one gets no more calls.
    transparencySetting = TransparencySetting(
      channel: FlutterMethodChannel(name: TransparencySetting.channel, binaryMessenger: messenger))
    // O2-116: the installed version, for one line in Settings.
    FlutterMethodChannel(name: AppVersionReport.channel, binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        result(call.method == "read" ? AppVersionReport.read() : FlutterMethodNotImplemented)
      }
    // OS-38: the correction said with the voice of the phone.
    FlutterMethodChannel(name: SpeechChannel.channel, binaryMessenger: messenger)
      .setMethodCallHandler { [speech] call, result in speech.handle(call, result: result) }
    // O2-161, O2-162: keyboard by cable or Bluetooth. Nothing is opened until Dart listens, and
    // CoreBluetooth is not touched until Dart calls the second channel.
    midiInput?.detach()
    let bluetooth = MidiBluetooth(central: CoreBluetoothCentral(), list: SystemBluetoothList())
    FlutterMethodChannel(name: MidiBluetooth.channel, binaryMessenger: messenger)
      .setMethodCallHandler { call, result in bluetooth.handle(call, result: result) }
#if DEBUG
    let midi = MidiInput(system: CoreMidiSystem(includeVirtual: true), keyboards: bluetooth)
    FlutterMethodChannel(name: VirtualKeyboard.channel, binaryMessenger: messenger)
      .setMethodCallHandler { [virtualKeyboard] call, result in virtualKeyboard.handle(call, result: result) }
#else
    let midi = MidiInput(system: CoreMidiSystem(includeVirtual: false), keyboards: bluetooth)
#endif
    midiInput = midi
    FlutterEventChannel(name: MidiInput.channel, binaryMessenger: messenger).setStreamHandler(midi)
  }
}

/// OST-203: while a sign-in, account or parental-consent screen is open (Dart
/// sends a COUNTED flag), an opaque cover is put over the scene's windows as
/// soon as the scene deactivates, so the app-switcher snapshot shows no form
/// content; it is removed when the scene activates again. It is hidden from
/// accessibility (VoiceOver is not affected) and does nothing while the flag
/// is off. Scene notifications are used (not a SceneDelegate override) because
/// FlutterSceneDelegate does not expose these callbacks to subclasses.
final class SensitiveScreenCover {
  /// Only touched on the main thread (channel handler + notifications).
  var active = false
  private var covers: [ObjectIdentifier: UIView] = [:]
  private var tokens: [NSObjectProtocol] = []

  init() {
    let center = NotificationCenter.default
    tokens.append(center.addObserver(forName: UIScene.willDeactivateNotification,
                                     object: nil, queue: .main) { [weak self] note in
      guard let self = self, self.active, let scene = note.object as? UIWindowScene else { return }
      self.show(on: scene)
    })
    tokens.append(center.addObserver(forName: UIScene.didActivateNotification,
                                     object: nil, queue: .main) { [weak self] note in
      guard let self = self, let scene = note.object as? UIScene else { return }
      self.hide(scene)
    })
    // A scene that goes away without activating again must not leave a stale
    // entry (its address could be reused by a later scene).
    tokens.append(center.addObserver(forName: UIScene.didDisconnectNotification,
                                     object: nil, queue: .main) { [weak self] note in
      guard let self = self, let scene = note.object as? UIScene else { return }
      self.hide(scene)
    })
  }

  deinit { tokens.forEach { NotificationCenter.default.removeObserver($0) } }

  private func show(on scene: UIWindowScene) {
    let id = ObjectIdentifier(scene)
    guard covers[id] == nil,
          let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first
    else { return }
    let view = UIView(frame: window.bounds)
    view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.backgroundColor = .systemBackground
    view.isUserInteractionEnabled = false
    view.isAccessibilityElement = false
    view.accessibilityElementsHidden = true
    window.addSubview(view)
    covers[id] = view
  }

  private func hide(_ scene: UIScene) {
    covers.removeValue(forKey: ObjectIdentifier(scene))?.removeFromSuperview()
  }
}

/// O2-080: "Reduce Transparency" of the iPhone, which Flutter does not report.
/// Dart reads it once ("read") and is told of each change ("changed").
final class TransparencySetting {
  static let channel = "com.yulalab.ostinato/reduce_transparency"
  private let center: NotificationCenter
  private var token: NSObjectProtocol?

  init(channel: FlutterMethodChannel, center: NotificationCenter = .default,
       isOn: @escaping () -> Bool = { UIAccessibility.isReduceTransparencyEnabled }) {
    self.center = center
    channel.setMethodCallHandler { call, result in
      guard call.method == "read" else { result(FlutterMethodNotImplemented); return }
      result(isOn())
    }
    token = center.addObserver(forName: UIAccessibility.reduceTransparencyStatusDidChangeNotification,
                               object: nil, queue: .main) { _ in
      channel.invokeMethod("changed", arguments: isOn())
    }
  }

  deinit { if let token = token { center.removeObserver(token) } }
}

/// O2-116: version and build number of the installed app, from its own bundle.
/// Nil when the bundle names no version; Dart then shows no line.
enum AppVersionReport {
  static let channel = "com.yulalab.ostinato/app_version"

  static func read(_ info: [String: Any]? = Bundle.main.infoDictionary) -> [String: String]? {
    guard let version = info?["CFBundleShortVersionString"] as? String else { return nil }
    var report = ["version": version]
    report["build"] = info?["CFBundleVersion"] as? String
    return report
  }
}

/// F4.2: what the setup wizard may warn about. Port names use the capture
/// route-tag vocabulary of `audio_route_state.dart` (`BuiltInMic`,
/// `HeadsetMic`, …); anything else is sent raw and maps to unknown in Dart.
/// `preferredMicrophoneMode` is the user's Control Center choice (iOS 15+);
/// reading it needs no camera or microphone permission.
enum AudioEnvironmentReport {
  static func read() -> [String: Any] {
    let route = AVAudioSession.sharedInstance().currentRoute
    var micMode = "unknown"
    if #available(iOS 15.0, *) {
      switch AVCaptureDevice.preferredMicrophoneMode {
      case .standard: micMode = "standard"
      case .voiceIsolation: micMode = "voiceIsolation"
      case .wideSpectrum: micMode = "wideSpectrum"
      @unknown default: micMode = "unknown"
      }
    }
    return [
      "platform": "ios",
      "inputs": route.inputs.map { name($0.portType) },
      "outputs": route.outputs.map { name($0.portType) },
      "micMode": micMode,
    ]
  }

  private static func name(_ port: AVAudioSession.Port) -> String {
    switch port {
    case .builtInMic: return "BuiltInMic"
    case .builtInSpeaker: return "Speaker"
    case .builtInReceiver: return "Receiver"
    case .headsetMic: return "HeadsetMic"
    case .headphones: return "Headphones"
    case .lineIn: return "LineIn"
    case .lineOut: return "LineOut"
    case .bluetoothHFP: return "BluetoothHFP"
    case .bluetoothA2DP: return "BluetoothA2DP"
    case .bluetoothLE: return "BluetoothLE"
    case .usbAudio: return "USBAudio"
    default: return port.rawValue
    }
  }
}

/// O2-078: the camera summaries are "saved on this phone", and the setup results
/// and the copies of damaged files are of no use on another one, so their
/// folders are left out of the iCloud and computer backup. The mark sits on the
/// folder and covers what Dart writes into it; it is set again at every start.
/// The names are `cameraSummaryFolder` and `deviceOnlyFolder` in
/// lib/app/account_data_directory.dart.
enum DeviceOnlyFolders {
  static let names = ["camera_summaries", "device_only"]

  static func keepOutOfBackup(
    in support: URL? = FileManager.default.urls(for: .applicationSupportDirectory,
                                                in: .userDomainMask).first
  ) {
    for name in names {
      guard var folder = support?.appendingPathComponent(name, isDirectory: true) else { return }
      do {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
      } catch {
        NSLog("DeviceOnlyFolders: backup mark not set")
      }
    }
  }
}

/// OS-38: says a sentence of the correction with the voice of the phone
/// (`com.yulalab.ostinato/speech`). On the device only; nothing is sent.
final class SpeechChannel {
  static let channel = "com.yulalab.ostinato/speech"

  private let synthesizer = AVSpeechSynthesizer()

  /// The voice of exactly `tag` (`pt-BR`), else of its language.
  private func voice(for tag: String) -> AVSpeechSynthesisVoice? {
    let wanted = tag == "zh-Hans" ? "zh-CN" : tag
    let language = wanted.prefix { $0 != "-" }
    let voices = AVSpeechSynthesisVoice.speechVoices()
    return voices.first { $0.language == wanted }
      ?? voices.first { $0.language.prefix { $0 != "-" } == language }
  }

  func handle(_ call: FlutterMethodCall, result: FlutterResult) {
    let arguments = call.arguments as? [String: Any]
    let tag = arguments?["language"] as? String ?? ""
    switch call.method {
    case "isAvailable":
      result(voice(for: tag) != nil)
    case "speak":
      guard let text = arguments?["text"] as? String, let voice = voice(for: tag) else {
        result(FlutterError(code: "no_voice", message: nil, details: nil))
        return
      }
      synthesizer.stopSpeaking(at: .immediate)
      let utterance = AVSpeechUtterance(string: text)
      utterance.voice = voice
      synthesizer.speak(utterance)
      result(nil)
    case "stop":
      synthesizer.stopSpeaking(at: .immediate)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
