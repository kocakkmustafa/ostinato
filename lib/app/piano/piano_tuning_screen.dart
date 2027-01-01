import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;

import '../app_locale.dart';
import '../app_theme.dart';
import '../curriculum/v1_lesson.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/text_row.dart';
import '../design/widgets.dart';
import '../practice/loop/hearing_hint_copy.dart';
import '../practice/loop/reference_listen.dart';
import '../practice/loop/sound_listen_bar.dart';
import '../practice/practice_audio_input.dart';
import '../practice/setup/setup_profile_store.dart';
import '../tuner/tuner_controller.dart' show TunerPhase;
import '../tuner/tunings.dart' show midiNoteName;
import '../ui_copy.dart';
import 'lesson_sounds.dart';
import 'piano_tuning.dart';
import 'piano_tuning_controller.dart';
import 'piano_copy.dart';

/// `+12`, `−7` or `0`: whole cents with a sign.
String signedCents(double cents) {
  final whole = cents.round();
  return whole > 0
      ? '+$whole'
      : whole < 0
      ? '−${-whole}'
      : '0';
}

/// O2-164: the tuning check of `pno-s1-m01-06`. Three keys, one value on this
/// phone; shown, measured again and deleted here. No lesson opens from it.
class PianoTuningScreen extends StatefulWidget {
  const PianoTuningScreen({
    super.key,
    required this.lesson,
    this.controller,
    this.port,
    this.openSettings = openAppSettings,
  });

  final V1Lesson lesson;

  /// Tests replace it; it is not disposed here then.
  final PianoTuningController? controller;
  final ReferencePlaybackPort? Function(BuildContext context)? port;
  final Future<bool> Function() openSettings;

  @override
  State<PianoTuningScreen> createState() => _PianoTuningScreenState();
}

class _PianoTuningScreenState extends State<PianoTuningScreen>
    with WidgetsBindingObserver {
  late final PianoTuningController _c =
      widget.controller ??
      PianoTuningController(store: FileSetupProfileStore.device);
  final _listen = ReferenceListenController();

  /// Between the tap on Start and the open microphone.
  bool _opening = false;
  bool _away = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _c.addListener(_changed);
    unawaited(_c.load());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _away =
        state == AppLifecycleState.paused || state == AppLifecycleState.hidden;
    if (!_away) return;
    if (_c.active) unawaited(_c.stop());
    unawaited(_listen.stop());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c.removeListener(_changed);
    if (widget.controller == null) {
      _c.dispose();
    } else {
      unawaited(_c.stop());
    }
    _listen.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_opening || !_c.canStart) return;
    setState(() => _opening = true);
    _listen.microphoneStart(this, underWay: true);
    try {
      // The three keys must never be measured from the phone's own speaker.
      await _listen.stop();
      if (!mounted || _away) return;
      // A held microphone is closed first, as on the tuner.
      if (!_c.captureGateReady) {
        if (!await _c.closeAgain()) return;
        if (!mounted || _away || !(ModalRoute.of(context)?.isCurrent ?? true)) {
          return;
        }
      }
      await startPracticeCapture(context, (action) async {
        if (!mounted || _away) return action?.retire();
        await _c.start(captureAction: action);
      });
    } finally {
      _listen.microphoneStart(this, underWay: false);
      _opening = false;
      if (mounted) setState(() {});
    }
  }

  String _t(UiCopy copy, [Map<String, Object?> values = const {}]) =>
      uiText(context, copy, values: values);

  String _note(int midi) => musicPitch(context, midiNoteName(midi));
  String get _keys => kPianoTuningKeys.map(_note).join(', ');

  TextStyle get _body => hankenText(size: OstinatoType.smallPlus, height: 1.45);
  TextStyle get _small => hankenText(
    size: OstinatoType.captionPlus,
    color: OstinatoPalette.of(context).textMuted,
    height: 1.4,
  );
  TextStyle get _heading =>
      hankenText(size: OstinatoType.bodyPlus, weight: FontWeight.w600);

  /// [live] never while the microphone is open: a screen reader would speak
  /// into the measurement.
  Widget _p(
    String text, {
    String? key,
    TextStyle? style,
    bool heading = false,
    bool live = false,
  }) => Padding(
    padding: const EdgeInsets.only(top: OstinatoSpace.sm),
    child: Semantics(
      header: heading,
      liveRegion: live,
      child: Text(
        text,
        key: key == null ? null : Key(key),
        style: heading ? _heading : style ?? _body,
      ),
    ),
  );

  Widget _button(
    String key,
    String label,
    VoidCallback? onPressed, {
    bool quiet = false,
  }) {
    final child = Text(label, textAlign: TextAlign.center);
    return Padding(
      padding: const EdgeInsets.only(top: OstinatoSpace.sm),
      child: SizedBox(
        width: double.infinity,
        child: quiet
            ? OutlinedButton(key: Key(key), onPressed: onPressed, child: child)
            : FilledButton(key: Key(key), onPressed: onPressed, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = OstinatoPalette.of(context);
    final running = _opening || _c.active;
    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            OstinatoSpace.lg,
            OstinatoSpace.smPlus,
            OstinatoSpace.lg,
            OstinatoSpace.xxlMinus,
          ),
          children: [
            TextRow(
              children: [
                GlassIconButton(
                  icon: '‹',
                  semanticLabel: localized(context, 'Back', 'Geri'),
                  onTap: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: OstinatoSpace.md),
                Expanded(
                  child: Text(
                    widget.lesson.title.of(context),
                    style: hankenText(
                      size: OstinatoType.titlePlus,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (running) ..._running() else ..._still(),
          ],
        ),
      ),
    );
  }

  List<Widget> _running() {
    final run = _c.run;
    final key = run?.key;
    final listening = _c.phase == TunerPhase.listening && key != null;
    return [
      _p(
        listening
            ? _t(PianoTuningCopy.playKey, {'v0': _note(key)})
            : _t(PianoTuningCopy.quiet),
        key: 'piano-tuning-ask',
        heading: true,
      ),
      if (listening)
        _p(switch (_c.step) {
          PianoTuningStep.waiting ||
          PianoTuningStep.accepted => _t(PianoTuningCopy.listening),
          PianoTuningStep.steadying => _t(PianoTuningCopy.steadying),
          PianoTuningStep.unsure => _t(PianoTuningCopy.unsure),
          PianoTuningStep.otherKey => _t(PianoTuningCopy.otherKey, {
            'v0': _note(key),
          }),
        }, key: 'piano-tuning-step'),
      _p(
        _t(PianoTuningCopy.keysRead, {
          'v0': run?.keyCents.length ?? 0,
          'v1': kPianoTuningKeys.length,
        }),
        key: 'piano-tuning-read',
        style: _small,
      ),
      ..._read(run?.keyCents ?? const []),
      _button(
        'piano-tuning-stop',
        localized(context, 'Stop', 'Durdur'),
        _c.active ? () => unawaited(_c.stop()) : null,
        quiet: true,
      ),
    ];
  }

  List<Widget> _read(List<double> cents) => [
    for (final (i, c) in cents.indexed)
      _p(
        _t(PianoTuningCopy.keyCents, {
          'v0': _note(kPianoTuningKeys[i]),
          'v1': signedCents(c),
        }),
        key: 'piano-tuning-key-$i',
      ),
  ];

  List<Widget> _still() {
    final result = _c.result;
    final failure = switch (_c.phase) {
      TunerPhase.permissionDenied ||
      TunerPhase.permissionDeniedPermanent => PianoTuningCopy.denied,
      TunerPhase.unsupportedInput => PianoTuningCopy.builtInOnly,
      TunerPhase.unavailable => PianoTuningCopy.stopped,
      _ when _c.cutOff => PianoTuningCopy.stopped,
      _ => null,
    };
    final saved = _c.saved;
    // Not on the phone: "saved" would be untrue, and so would "none is saved"
    // beside an older value that is still there.
    final untold =
        _c.saveFailed && (result is PianoTuningKept || saved != null);
    return [
      if (_c.saveFailed)
        _p(
          _t(PianoTuningCopy.saveFailed),
          key: 'piano-tuning-save-failed',
          live: true,
        ),
      if (result != null && !untold) ...[
        _p(
          switch (result) {
            PianoTuningKept() => _t(PianoTuningCopy.kept),
            PianoTuningUneven() => _t(PianoTuningCopy.uneven),
            PianoTuningTooFar() => _t(PianoTuningCopy.tooFar, {
              'v0': kPianoMaxOffsetCents.round(),
            }),
          },
          key: 'piano-tuning-result',
          heading: true,
          live: true,
        ),
        ..._read(_c.run?.keyCents ?? const []),
      ],
      if (failure != null) ...[
        _p(_t(failure), key: 'piano-tuning-failure', live: true),
        if (failure == PianoTuningCopy.denied)
          _button(
            'piano-tuning-settings',
            _t(HearingHintCopy.openSettings),
            () => unawaited(widget.openSettings()),
            quiet: true,
          ),
      ],
      if (_c.loaded)
        Padding(
          padding: const EdgeInsets.only(top: OstinatoSpace.md),
          child: GlassCard(
            key: const Key('piano-tuning-saved'),
            padding: const EdgeInsets.all(OstinatoSpace.mdPlus),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (saved == null)
                  Text(_t(PianoTuningCopy.none), style: _body)
                else ...[
                  Text(
                    _t(PianoTuningCopy.saved, {'v0': signedCents(saved.cents)}),
                    key: const Key('piano-tuning-value'),
                    style: _body,
                  ),
                  _p(
                    _t(PianoTuningCopy.savedAt, {
                      'v0': MaterialLocalizations.of(
                        context,
                      ).formatMediumDate(saved.measuredAt.toLocal()),
                    }),
                    style: _small,
                  ),
                  _button(
                    'piano-tuning-delete',
                    _t(PianoTuningCopy.delete),
                    () => unawaited(_c.delete()),
                    quiet: true,
                  ),
                ],
              ],
            ),
          ),
        ),
      _p(_t(PianoTuningCopy.how, {'v0': _keys}), key: 'piano-tuning-how'),
      _button(
        'piano-tuning-start',
        saved == null
            ? localized(context, 'Start', 'Başlat')
            : _t(PianoTuningCopy.again),
        _c.canStart ? () => unawaited(_start()) : null,
      ),
      const SizedBox(height: OstinatoSpace.md),
      SoundListenBar(
        controller: _listen,
        sound: noteRowSound(kPianoTuningKeys, seconds: 3),
        label: _t(PianoTuningCopy.listen, {'v0': _keys}),
        enabled: _c.canStart,
        port: widget.port,
      ),
    ];
  }
}
