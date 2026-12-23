import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:permission_handler/permission_handler.dart';

import '../app_locale.dart';
import '../app_theme.dart';
import '../audio/audio_input_controller.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/widgets.dart';
import '../practice/loop/hearing_hint_copy.dart';
import '../practice/practice_audio_input.dart';
import '../practice/setup/audio_environment.dart';
import '../practice/setup/latency_calibration.dart';
import '../practice/setup/setup_profile_store.dart';
import '../ui_copy.dart';
import 'bluetooth_pairing.dart';
import 'keyboard_offset.dart';
import 'keyboard_offset_controller.dart';
import 'midi_bluetooth_port.dart';
import 'midi_event.dart';
import 'midi_keyboard.dart';
import 'midi_keyboard_copy.dart';

/// O2-162: which keyboard is connected, connecting one over Bluetooth, and the
/// tapping step for its delay. Opening the page listens for keyboards; it asks
/// the phone for nothing until a button is tapped.
class MidiKeyboardScreen extends StatefulWidget {
  const MidiKeyboardScreen({
    super.key,
    required this.keyboard,
    this.bluetooth,
    this.store,
    this.environment = const AudioEnvironmentProbe(),
    this.createAudio = createPracticeAudioInput,
    this.openSettings = openAppSettings,
  });

  final MidiKeyboard keyboard;

  /// Null while Bluetooth is switched off in this build.
  final MidiBluetoothPort? bluetooth;
  final SetupProfileStore? store;
  final AudioEnvironmentProbe environment;
  final AudioInputController Function() createAudio;
  final Future<bool> Function() openSettings;

  @override
  State<MidiKeyboardScreen> createState() => _MidiKeyboardScreenState();
}

class _MidiKeyboardScreenState extends State<MidiKeyboardScreen>
    with WidgetsBindingObserver {
  late final SetupProfileStore _store =
      widget.store ?? FileSetupProfileStore.device;
  late final BluetoothPairing? _pairing = switch (widget.bluetooth) {
    final port? => BluetoothPairing(port, widget.keyboard),
    null => null,
  };
  AudioInputController? _audio;
  KeyboardOffsetController? _offset;

  Map<String, KeyboardOffset> _offsets = const {};
  CalibrationRoute? _output;

  /// Before the first read is done nothing is said about the timing.
  bool _wasRead = false;
  int _paired = 0;
  bool _wasAway = false;
  KeyboardOffsetPhase? _phase;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.keyboard.sources.addListener(_changed);
    widget.keyboard.status.addListener(_changed);
    _pairing?.addListener(_changed);
    widget.keyboard.start(this);
    unawaited(_read());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A question or list of the phone only makes the app inactive.
    if (state == AppLifecycleState.paused) _wasAway = true;
    if (state != AppLifecycleState.resumed) return;
    if (_wasAway) _pairing?.returned();
    _wasAway = false;
    unawaited(_read());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.keyboard.sources.removeListener(_changed);
    widget.keyboard.status.removeListener(_changed);
    _pairing?.dispose();
    _offset?.dispose();
    unawaited(_audio?.dispose());
    widget.keyboard.stop(this);
    super.dispose();
  }

  void _changed() {
    setState(() {});
    unawaited(_read());
  }

  /// A key that was heard changes a number only; nothing is read for it.
  void _offsetChanged() {
    final phase = _offset?.phase;
    if (phase == _phase) return setState(() {});
    _phase = phase;
    _changed();
  }

  /// What cannot be read stays unknown: no offset, nothing to forget.
  Future<void> _read() async {
    final env = await widget.environment.read();
    var offsets = const <String, KeyboardOffset>{};
    var paired = 0;
    try {
      offsets = (await _store.load()).keyboardOffsets;
    } on Object {
      // Unknown.
    }
    try {
      paired = await widget.bluetooth?.pairedCount() ?? 0;
    } on Object {
      // Unknown.
    }
    if (!mounted) return;
    setState(() {
      _wasRead = true;
      _output = calibrationRouteOf(AudioRoute.unknown, env);
      _offsets = offsets;
      _paired = paired;
    });
  }

  Future<void> _forget() async {
    try {
      await widget.bluetooth?.forgetPaired();
    } on Object {
      // The count below tells whether it worked.
    }
    if (mounted) await _read();
  }

  Future<void> _measure(MidiSource source) async {
    final offset = _offset ??= KeyboardOffsetController(
      audio: _audio ??= widget.createAudio(),
      keyboard: widget.keyboard,
      store: _store,
      environment: widget.environment,
    )..addListener(_offsetChanged);
    await startPracticeCapture(
      context,
      (action) => offset.start(source, captureAction: action),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sources = <MidiSource>[];
    for (final s in widget.keyboard.sources.value) {
      if (!sources.any(s.isSameKeyboard)) sources.add(s);
    }
    final pairing = _pairing;
    return Scaffold(
      backgroundColor: OstinatoPalette.of(context).surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            OstinatoSpace.xlMinus,
            OstinatoSpace.mdPlus,
            OstinatoSpace.xlMinus,
            OstinatoSpace.xxl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              GlassIconButton(
                icon: '‹',
                semanticLabel: localized(context, 'Back', 'Geri'),
                onTap: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: OstinatoSpace.xl),
              Semantics(
                header: true,
                child: Text(
                  uiText(context, MidiKeyboardCopy.title),
                  style: hankenText(
                    size: OstinatoType.display,
                    weight: FontWeight.w600,
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(height: OstinatoSpace.md),
              _text(MidiKeyboardCopy.intro),
              const SizedBox(height: OstinatoSpace.xl),
              if (widget.keyboard.status.value ==
                  MidiKeyboardStatus.unavailable) ...[
                _live(
                  _text(
                    MidiKeyboardCopy.unavailable,
                    key: const Key('midi-unavailable'),
                  ),
                ),
                _button(
                  ('Try again', 'Tekrar dene'),
                  const Key('midi-retry'),
                  () => widget.keyboard.start(this),
                ),
              ] else if (sources.isEmpty)
                _live(
                  _text(
                    MidiKeyboardCopy.noneConnected,
                    key: const Key('midi-none-connected'),
                  ),
                ),
              for (final source in sources) _keyboard(source),
              // A measurement that lost its keyboard still says so.
              if (_offset case final o?
                  when o.source != null &&
                      !sources.any(o.source!.isSameKeyboard))
                _measurement(o),
              if (pairing != null) ..._bluetooth(pairing),
              if (pairing == null && sources.isEmpty) ...[
                const SizedBox(height: OstinatoSpace.md),
                _text(MidiKeyboardCopy.otherWays, small: true),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _keyboard(MidiSource source) {
    final key = keyboardOffsetKey(source, _output);
    final offset = _offset;
    final busy = offset != null && (offset.busy || offset.closing);
    final mine = offset?.source?.isSameKeyboard(source) ?? false;
    final known = _offsets.containsKey(key);
    return Padding(
      padding: const EdgeInsets.only(bottom: OstinatoSpace.md),
      child: GlassCard(
        padding: const EdgeInsets.all(OstinatoSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              source.name.isEmpty
                  ? uiText(context, MidiKeyboardCopy.title)
                  : source.name,
              style: hankenText(
                size: OstinatoType.lead,
                weight: FontWeight.w600,
              ),
            ),
            _live(
              _text(
                source.bluetooth
                    ? MidiKeyboardCopy.byBluetooth
                    : MidiKeyboardCopy.byCable,
              ),
            ),
            const SizedBox(height: OstinatoSpace.sm),
            // Live: a measurement that worked says so here and nowhere else.
            if (_wasRead)
              _live(
                _text(
                  known
                      ? MidiKeyboardCopy.timingMeasured
                      : MidiKeyboardCopy.timingNotJudged,
                  key: const Key('midi-timing'),
                  small: true,
                ),
              ),
            if (mine) _measurement(offset!),
            // Without a name or model, or a known output, nothing to keep it by.
            if (_wasRead && key == null)
              _text(
                MidiKeyboardCopy.cannotMeasure,
                key: const Key('midi-cannot-measure'),
                small: true,
              ),
            if (key != null && !busy) ...[
              const SizedBox(height: OstinatoSpace.sm),
              _text(MidiKeyboardCopy.measureHow, small: true),
              _text(MidiKeyboardCopy.measureMicrophone, small: true),
              _button(
                MidiKeyboardCopy.measure,
                const Key('midi-measure'),
                (_pairing?.busy ?? false) ? null : () => _measure(source),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _measurement(KeyboardOffsetController offset) {
    final copy = switch (offset.phase) {
      KeyboardOffsetPhase.idle => null,
      KeyboardOffsetPhase.starting ||
      KeyboardOffsetPhase.clicking => MidiKeyboardCopy.measureHow,
      KeyboardOffsetPhase.done => switch (offset.result) {
        KeyboardOffsetTooFewTaps() => MidiKeyboardCopy.tooFewTaps,
        KeyboardOffsetUneven() => MidiKeyboardCopy.uneven,
        _ => null,
      },
      KeyboardOffsetPhase.failed =>
        offset.failure == KeyboardOffsetFailure.microphone
            ? MidiKeyboardCopy.measureNoMicrophone
            : MidiKeyboardCopy.measureFailed,
    };
    if (copy == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: OstinatoSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _live(_text(copy, key: const Key('midi-measure-state'))),
          if (offset.busy) ...[
            _text(
              MidiKeyboardCopy.keysHeard,
              values: {'v0': offset.keysHeard},
              key: const Key('midi-keys-heard'),
            ),
            _button(
              ('Cancel', 'Vazgeç'),
              const Key('midi-measure-cancel'),
              offset.cancel,
            ),
          ],
          if (offset.failure == KeyboardOffsetFailure.microphone)
            _button(
              HearingHintCopy.openSettings,
              const Key('midi-microphone-settings'),
              () => unawaited(widget.openSettings()),
            ),
        ],
      ),
    );
  }

  List<Widget> _bluetooth(BluetoothPairing pairing) {
    final step = pairing.step;
    final state = switch (step) {
      BluetoothPairingStep.idle => null,
      BluetoothPairingStep.choosing => MidiKeyboardCopy.choosing,
      BluetoothPairingStep.connecting => MidiKeyboardCopy.connecting,
      BluetoothPairingStep.denied => MidiKeyboardCopy.denied,
      BluetoothPairingStep.blocked => MidiKeyboardCopy.blocked,
      BluetoothPairingStep.off => MidiKeyboardCopy.off,
      BluetoothPairingStep.unsupported => MidiKeyboardCopy.unsupported,
      BluetoothPairingStep.notConnected => MidiKeyboardCopy.notConnected,
    };
    final android = Theme.of(context).platform == TargetPlatform.android;
    return [
      const SizedBox(height: OstinatoSpace.md),
      if (step != BluetoothPairingStep.unsupported) ...[
        _text(MidiKeyboardCopy.reason, small: true),
        const SizedBox(height: OstinatoSpace.sm),
        PrimaryButton(
          key: const Key('midi-bluetooth-connect'),
          label: uiText(context, MidiKeyboardCopy.connect),
          onPressed: pairing.busy || (_offset?.busy ?? false)
              ? null
              : () => unawaited(pairing.connect()),
        ),
      ],
      if (state != null) ...[
        const SizedBox(height: OstinatoSpace.sm),
        _live(_text(state, key: Key('midi-bluetooth-${step.name}'))),
      ],
      if (step == BluetoothPairingStep.blocked) ...[
        if (android)
          _text(
            MidiKeyboardCopy.androidNearby,
            key: const Key('midi-bluetooth-nearby'),
            small: true,
          ),
        _button(
          HearingHintCopy.openSettings,
          const Key('midi-bluetooth-settings'),
          () => unawaited(widget.openSettings()),
        ),
      ],
      if (android && step == BluetoothPairingStep.notConnected) ...[
        const SizedBox(height: OstinatoSpace.sm),
        _text(
          MidiKeyboardCopy.androidLocation,
          key: const Key('midi-bluetooth-location'),
          small: true,
        ),
      ],
      if (state != null && !pairing.busy) ...[
        const SizedBox(height: OstinatoSpace.sm),
        _text(
          MidiKeyboardCopy.otherWays,
          key: const Key('midi-other-ways'),
          small: true,
        ),
      ],
      if (_paired > 0 && !pairing.busy)
        _button(
          MidiKeyboardCopy.forget,
          const Key('midi-bluetooth-forget'),
          () => unawaited(_forget()),
        ),
    ];
  }

  Widget _live(Widget child) => Semantics(liveRegion: true, child: child);

  Widget _text(
    UiCopy copy, {
    Key? key,
    bool small = false,
    Map<String, Object?> values = const {},
  }) => Text(
    uiText(context, copy, values: values),
    key: key,
    style: hankenText(
      size: small ? OstinatoType.small : OstinatoType.body,
      height: 1.45,
    ),
  );

  Widget _button(UiCopy copy, Key key, VoidCallback? onPressed) => TextButton(
    key: key,
    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    onPressed: onPressed,
    child: Text(uiText(context, copy)),
  );
}
