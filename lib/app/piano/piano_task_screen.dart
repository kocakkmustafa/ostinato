import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;

import '../../src/rust/api.dart';
import '../app_locale.dart';
import '../app_theme.dart';
import '../audio/audio_input_controller.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/text_row.dart';
import '../design/widgets.dart';
import '../drill/drill_sound.dart' show renderDrillSound;
import '../midi/midi_bluetooth_port.dart';
import '../midi/midi_event.dart';
import '../midi/midi_keyboard.dart';
import '../midi/midi_keyboard_copy.dart';
import '../midi/midi_keyboard_screen.dart';
import '../practice/loop/hearing_hint_copy.dart';
import '../practice/loop/practice_judge.dart' show JudgeConfig;
import '../practice/loop/practice_loop_hints.dart';
import '../practice/loop/practice_marks.dart';
import '../practice/loop/practice_outcome.dart';
import '../practice/loop/practice_session_controller.dart';
import '../practice/loop/practice_transport.dart';
import '../practice/loop/reference_copy.dart';
import '../practice/loop/reference_listen.dart';
import '../practice/loop/rust_bridge_loader.dart';
import '../practice/practice_audio_input.dart';
import '../practice/setup/audio_environment.dart';
import '../practice/setup/setup_profile_store.dart';
import '../test_flow/test_flow_copy.dart';
import '../ui_copy.dart';
import 'piano_copy.dart';
import 'piano_key_run.dart';
import 'piano_staff.dart';
import 'piano_task.dart';
import 'piano_tuning.dart';
import 'piano_tuning_screen.dart' show signedCents;

/// Builds the run that listens with the microphone. It gets a [SingleKeyLine]
/// and nothing else, so it can never be asked for keys that sound together.
/// [tuning]: what the tuning check measured, null = standard pitch.
typedef PianoMicSession =
    PracticeSessionController Function(
      SingleKeyLine line,
      PianoTask task,
      AudioInputController audio,
      PianoTuning? tuning,
    );

@visibleForTesting
PracticeSessionController pianoMicSession(
  SingleKeyLine line,
  PianoTask task,
  AudioInputController audio,
  PianoTuning? tuning,
) => PracticeSessionController(
  score: line.score,
  tempo: _tempoOf(task, null),
  audio: audio,
  freeTempo: task.tempo == null,
  guitar: false,
  criteria: PassCriteria.forLesson(task.lesson, score: line.score),
  // Moves the pitch window to the piano; it does not widen it.
  config: JudgeConfig(tuningOffsetCents: tuning?.cents ?? 0),
  // No `setup`: that one writes the route of the run into the profile, and
  // this page stores nothing.
);

/// A lesson without a tempo waits for each key; 60 is never heard.
PracticeTempo _tempoOf(PianoTask task, int? bpm) => PracticeTempo(
  openBpm: task.tempo?.open ?? 60,
  targetBpm: task.tempo?.target ?? 60,
  bpm: bpm,
);

/// One row of the choice: the microphone, a connected keyboard, or a kind of
/// keyboard of which none is connected ([source] null).
typedef _Choice = ({PianoInput input, MidiSource? source});

/// O2-166: the page as one try at a part of a level test: the target tempo
/// only, one run, and [onResult] hears whether it passed. A run that was
/// stopped or broke off tells nothing.
final class PianoTestTry {
  const PianoTestTry({required this.hearFirst, required this.onResult});

  /// False for a line just made: it sounds only after the try.
  final bool hearFirst;
  final ValueChanged<bool> onResult;
}

/// O2-166: the page as one of the new lines of a reading lesson: one run, then
/// [onNext]. It sounds and shows its names only after the run, and no verdict
/// is given.
final class PianoReading {
  const PianoReading({
    required this.number,
    required this.of,
    required this.onNext,
    this.input,
    this.bpm,
  });

  final int number, of;

  /// What the line before was played with.
  final PianoInput? input;
  final int? bpm;

  /// [played]: the run came to its end, so the line counts.
  final void Function({
    required bool played,
    required PianoInput? input,
    required int bpm,
  })
  onNext;
}

/// O2-164: the written line of a piano lesson. The person chooses what tells
/// the app which keys were played, sees what is in use and what happens when
/// it goes away, and every result names its judge and where the piano sound
/// comes from. Nothing is stored; no lesson opens from here.
class PianoTaskScreen extends StatefulWidget {
  const PianoTaskScreen({
    super.key,
    required this.task,
    this.keyboard,
    this.bluetooth,
    this.store,
    this.environment = const AudioEnvironmentProbe(),
    this.createAudio,
    this.loadJudge = loadRustBridge,
    this.judge = judgeKeyRun,
    this.micSession = pianoMicSession,
    this.port,
    this.openSettings = openAppSettings,
    this.test,
    this.reading,
  });

  final PianoTask task;

  /// Null while keyboards are switched off in this build: then none is offered.
  final MidiKeyboard? keyboard;

  /// Null while Bluetooth is switched off in this build.
  final MidiBluetoothPort? bluetooth;
  final SetupProfileStore? store;
  final AudioEnvironmentProbe environment;
  final AudioInputController Function()? createAudio;
  final Future<void> Function() loadJudge;
  final KeyJudge judge;
  final PianoMicSession micSession;
  final ReferencePlaybackPort? Function(BuildContext context)? port;
  final Future<bool> Function() openSettings;
  final PianoTestTry? test;
  final PianoReading? reading;

  @override
  State<PianoTaskScreen> createState() => _PianoTaskScreenState();
}

class _PianoTaskScreenState extends State<PianoTaskScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  PianoTask get _task => widget.task;
  late final SetupProfileStore _store =
      widget.store ?? FileSetupProfileStore.device;
  final _listen = ReferenceListenController();
  late final Ticker _ticker = createTicker((_) => _mic?.tick());

  AudioInputController? _audio;
  PianoKeyRun? _keys;
  PracticeSessionController? _mic;

  /// O2-164: what [_mic] was made with.
  PianoTuning? _tuning;

  /// Null until the judge has read it, or when it cannot.
  KeyRunReport? _line;
  bool _unavailable = false;
  SingleKeyLine? _single;
  List<String> _names = const [];

  /// The person's choice, or the keyboard that was found connected.
  _Choice? _chosen;

  /// What the last run was started with; its result is the one shown.
  _Choice? _ran;
  late int _bpm =
      widget.reading?.bpm ??
      (_oneRun ? _task.tempo?.target : _task.tempo?.open) ??
      60;
  late bool _click = _oneRun;

  /// A part of a test or a line to read: one run with the click.
  bool get _oneRun => widget.test != null || widget.reading != null;

  /// Null until that run is over.
  ({bool? passed})? _tried;

  /// Between the tap on Start and the run: the listening stops, the phone may
  /// ask for the microphone.
  bool _opening = false;
  bool _away = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _listen.addListener(_changed);
    final keyboard = widget.keyboard;
    if (keyboard != null) {
      keyboard.sources.addListener(_changed);
      keyboard.status.addListener(_changed);
      keyboard.start(this);
    }
    if (widget.reading?.input case final input?) {
      _chosen = _choices.where((c) => c.input == input).firstOrNull;
    }
    _adopt();
    unawaited(_read());
  }

  Future<void> _read() async {
    try {
      await widget.loadJudge();
      final line = _task.schedule(widget.judge);
      _line = line;
      _single = SingleKeyLine.of(_task, line);
      _names = _task.names(line);
    } on Object {
      _unavailable = true;
    }
    if (mounted) setState(() {});
  }

  void _changed() {
    if (!mounted) return;
    setState(_adopt);
    _endTry();
  }

  bool get _micHeardNothing =>
      _mic?.phase == PracticePhase.finished &&
      (_mic!.summary?.correct ?? 0) + (_mic!.summary?.different ?? 0) == 0;

  void _endTry() {
    final ran = _ran;
    if (!_oneRun || ran == null || _tried != null) return;
    final bool? passed;
    if (ran.input.isKeyboard) {
      final keys = _keys;
      if (keys?.phase != PianoKeyPhase.finished &&
          keys?.phase != PianoKeyPhase.failed &&
          !(keys?.nothingPlayed ?? false)) {
        return;
      }
      // Without access nothing was tried.
      if (keys!.failure == PianoKeyFailure.microphone) return;
      passed = keys.result?.passes(_task.lesson);
    } else {
      switch (_mic?.phase) {
        case PracticePhase.finished:
          final summary = _mic!.summary;
          // A line nobody was heard on was not read.
          passed = widget.reading != null && _micHeardNothing
              ? null
              : summary != null && microphonePasses(summary, _task.lesson);
        // Without access nothing was tried.
        case PracticePhase.failed when _mic!.failure == 'permission':
          return;
        case PracticePhase.failed || PracticePhase.paused:
          passed = null;
        case _:
          return;
      }
    }
    setState(() => _tried = (passed: passed));
    if (passed != null) widget.test?.onResult(passed);
  }

  /// A connected keyboard is taken until the person chooses. Once chosen it
  /// stays chosen, also when it goes away: the app never changes over to the
  /// microphone by itself.
  void _adopt() {
    final chosen = _chosen;
    if (chosen == null) {
      _chosen = _choices.where((c) => c.source != null).firstOrNull;
    } else if (chosen.input.isKeyboard && chosen.source == null) {
      // The person waits for a keyboard of this kind.
      _chosen = _choices.firstWhere(
        (c) => c.input == chosen.input,
        orElse: () => chosen,
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _away =
        state == AppLifecycleState.paused || state == AppLifecycleState.hidden;
    if (!_away) return;
    _keys?.interrupt();
    unawaited(_mic?.pauseForBackground());
    unawaited(_listen.stop());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _listen
      ..removeListener(_changed)
      ..dispose();
    _keys?.dispose();
    _mic?.dispose();
    unawaited(_audio?.dispose());
    final keyboard = widget.keyboard;
    if (keyboard != null) {
      keyboard.sources.removeListener(_changed);
      keyboard.status.removeListener(_changed);
      keyboard.stop(this);
    }
    super.dispose();
  }

  // The inputs ---------------------------------------------------------------

  /// Every connected keyboard once: two outputs of one are one row.
  List<MidiSource> _sourcesOf(PianoInput input) {
    final found = <MidiSource>[];
    for (final s in widget.keyboard?.sources.value ?? const <MidiSource>[]) {
      if (s.bluetooth == (input == PianoInput.bluetooth) &&
          !found.any(s.isSameKeyboard)) {
        found.add(s);
      }
    }
    return found;
  }

  List<_Choice> get _choices => [
    (input: PianoInput.microphone, source: null),
    if (widget.keyboard != null)
      for (final input in [PianoInput.cable, PianoInput.bluetooth])
        if (_sourcesOf(input) case final found when found.isNotEmpty)
          for (final s in found) (input: input, source: s)
        else if (input == PianoInput.cable || widget.bluetooth != null)
          // Without the port none can be connected here, but one that the
          // phone itself has connected still works.
          (input: input, source: null),
  ];

  /// The row of the choice. Null: that keyboard is gone and another one of its
  /// kind is there; the app does not change over by itself.
  _Choice? get _selected {
    final choices = _choices;
    final chosen = _chosen;
    if (chosen == null) return _single == null ? null : choices.first;
    for (final c in choices) {
      if (c.input != chosen.input) continue;
      final source = c.source;
      if (source == null || (chosen.source?.isSameKeyboard(source) ?? true)) {
        return c;
      }
    }
    return null;
  }

  bool _ready(_Choice c) =>
      c.input.isKeyboard ? c.source != null : _single != null;

  /// What a run would use now.
  _Choice? get _inUse => switch (_selected) {
    final c? when _ready(c) => c,
    _ => null,
  };

  String _name(_Choice choice) {
    final kind = _t(switch (choice.input) {
      PianoInput.microphone => PianoCopy.microphone,
      PianoInput.cable => PianoCopy.cable,
      PianoInput.bluetooth => PianoCopy.bluetooth,
    });
    final name = choice.source?.name ?? '';
    return name.isEmpty ? kind : '$kind · $name';
  }

  // The run ------------------------------------------------------------------

  bool get _micRuns => _mic?.running ?? false;
  bool get _busy => _opening || _micRuns || (_keys?.busy ?? false);

  AudioInputController _audioInput() => _audio ??=
      widget.createAudio?.call() ??
      createPracticeAudioInput(
        // Debug fake microphone only.
        lesson: switch (_single) {
          null => null,
          final line => () => (
            score: line.score,
            countInBeats: _mic?.plan?.countInBeats ?? line.score.beatsPerBar,
            loop: null,
            heldMidi: switch (_mic?.heldEvent) {
              final held? => line.score.events[held].midi,
              null => null,
            },
          ),
        },
      );

  Future<void> _start() async {
    final input = _inUse;
    if (input == null || _busy || _line == null) return;
    final source = input.source;
    // What the last run left must not be taken for this one.
    _keys?.forget();
    setState(() {
      _opening = true;
      _chosen = input;
      _ran = null;
    });
    try {
      await _listen.stop();
      // The microphone of the last run, whichever it was.
      await _mic?.microphoneClosed();
      if (!mounted || _away) return;
      _ran = input;
      if (source != null) {
        await _startKeys(source);
      } else {
        await _startMicrophone(_single!);
      }
    } finally {
      _opening = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _startKeys(MidiSource source) async {
    final run = _keys ??= PianoKeyRun(
      task: _task,
      keyboard: widget.keyboard!,
      audio: _audioInput(),
      store: _store,
      judge: widget.judge,
      environment: widget.environment,
    )..addListener(_changed);
    if (!_click || _task.tempo == null) return run.start(source);
    await startPracticeCapture(context, (action) async {
      if (!mounted) return action?.retire();
      await run.start(source, bpm: _bpm, captureAction: action);
    });
  }

  Future<PianoTuning?> _readTuning() async {
    try {
      return (await _store.load()).pianoTuning;
    } on Object {
      return null;
    }
  }

  Future<void> _startMicrophone(SingleKeyLine line) async {
    final tuning = await _readTuning();
    if (!mounted) return;
    // Nothing ran: an older result must not come back.
    if (_away) {
      _ran = null;
      return;
    }
    if (_mic case final old?
        when old.phase == PracticePhase.paused ||
            tuning?.cents != _tuning?.cents) {
      // The app was away: a paused run keeps its tempo; this is a new one. Or
      // the piano was measured again.
      old
        ..removeListener(_micChanged)
        ..dispose();
      _mic = null;
    }
    _tuning = tuning;
    final session = _mic ??= widget.micSession(
      line,
      _task,
      _audioInput(),
      tuning,
    )..addListener(_micChanged);
    session.tempo = _tempoOf(_task, _bpm);
    var began = false;
    await startPracticeCapture(context, (action) async {
      if (!mounted) return action?.retire();
      began = true;
      await session.start(captureAction: action);
    });
    // The question for the microphone ended it: the same.
    if (!began) _ran = null;
  }

  void _micChanged() {
    if (_micRuns != _ticker.isActive) {
      _micRuns ? unawaited(_ticker.start()) : _ticker.stop();
    }
    _changed();
  }

  /// Stopped by the person: no result.
  void _stop() {
    _keys?.cancel();
    if (_micRuns) unawaited(_mic!.stopForSetup());
    setState(() {
      _ran = null;
      if (_oneRun) _tried = (passed: null);
    });
  }

  // Listening ----------------------------------------------------------------

  Future<void> _play() async {
    final line = _line;
    if (line == null || _busy) return;
    await _mic?.microphoneClosed();
    if (!mounted || _busy) return;
    final port = (widget.port ?? ReferenceRoutePort.of)(context);
    final sound = pianoLineSound(line, _bpm).sound;
    await _listen.playClip(
      port,
      () async => (
        samples: await Isolate.run(
          () => renderDrillSound(sound, sampleRate: kReferenceSampleRate),
        ),
        sampleRate: kReferenceSampleRate,
      ),
      bpm: _bpm,
    );
  }

  // The page -----------------------------------------------------------------

  String _t(UiCopy copy, [Map<String, Object?> values = const {}]) =>
      uiText(context, copy, values: values);

  TextStyle get _body => hankenText(size: OstinatoType.smallPlus, height: 1.45);
  TextStyle get _small => hankenText(
    size: OstinatoType.captionPlus,
    color: OstinatoPalette.of(context).textMuted,
    height: 1.4,
  );
  TextStyle get _heading =>
      hankenText(size: OstinatoType.bodyPlus, weight: FontWeight.w600);

  /// [live]: a screen reader says it by itself. Never while the microphone is
  /// open.
  Widget _p(String text, {Key? key, TextStyle? style, bool live = false}) =>
      Padding(
        padding: const EdgeInsets.only(top: OstinatoSpace.sm),
        child: Semantics(
          liveRegion: live,
          child: Text(text, key: key, style: style ?? _body),
        ),
      );

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(top: OstinatoSpace.lg),
    child: Semantics(header: true, child: Text(text, style: _heading)),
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
                    _task.lesson.title.of(context),
                    style: hankenText(
                      size: OstinatoType.titlePlus,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (widget.reading case final reading?)
              _p(
                _t(PianoCopy.lineOf, {'v0': reading.number, 'v1': reading.of}),
                key: const Key('piano-line-of'),
                style: _heading,
              ),
            if (widget.test != null && _tried == null && !_busy)
              if (_task.lesson.practice.pass.text case final rule?)
                _p(
                  rule.of(context),
                  key: const Key('piano-pass-rule'),
                  style: _small,
                ),
            if (_unavailable)
              _p(_t(PianoCopy.unavailable), key: const Key('piano-unavailable'))
            else if (_line case final line?) ...[
              if (_busy)
                ..._running()
              else ...[
                ..._outcome(),
                if (_tried == null) ...[
                  ..._inputs(),
                  ..._startPart(),
                ] else if (widget.reading case final reading?)
                  _button(
                    'piano-next-line',
                    _t(
                      _tried?.passed == null
                          ? PianoCopy.newLine
                          : reading.number < reading.of
                          ? PianoCopy.nextLine
                          : PianoCopy.backToLesson,
                    ),
                    () => reading.onNext(
                      played: _tried?.passed != null,
                      input: _chosen?.input,
                      bpm: _bpm,
                    ),
                  )
                else
                  _button(
                    'piano-back-to-test',
                    _t(PianoCopy.backToTest),
                    () => Navigator.of(context).pop(),
                  ),
                if ((widget.test?.hearFirst ?? widget.reading == null) ||
                    _tried != null)
                  ..._listening(line),
              ],
              ..._lineView(line),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _inputs() {
    final choices = _choices;
    final selected = _selected;
    final inUse = _inUse;
    final keyboard = widget.keyboard;
    return [
      _title(_t(PianoCopy.inputTitle)),
      RadioGroup<int>(
        groupValue: selected == null ? null : choices.indexOf(selected),
        onChanged: (v) => setState(() => _chosen = choices[v!]),
        child: Column(
          children: [
            for (final (i, c) in choices.indexed)
              RadioListTile<int>(
                key: Key(
                  // A second keyboard of one kind has its own row.
                  i > 0 && choices[i - 1].input == c.input
                      ? 'piano-input-${c.input.name}-$i'
                      : 'piano-input-${c.input.name}',
                ),
                contentPadding: EdgeInsets.zero,
                value: i,
                enabled: c.input.isKeyboard || _single != null,
                title: Text(
                  _name((input: c.input, source: null)),
                  style: _body,
                ),
                subtitle: Text(_state(c), style: _small),
              ),
          ],
        ),
      ),
      _p(
        inUse == null
            ? _t(
                widget.test == null
                    ? PianoCopy.noneInUse
                    : PianoCopy.testNoneInUse,
              )
            : _t(PianoCopy.inUse, {'v0': _name(inUse)}),
        key: const Key('piano-in-use'),
        style: _body.copyWith(fontWeight: FontWeight.w600),
        live: true,
      ),
      if (inUse != null && !inUse.input.isKeyboard)
        _p(
          _t(PianoCopy.micOpen),
          key: const Key('piano-mic-open'),
          style: _small,
        ),
      if (inUse != null)
        _p(
          _t(
            inUse.input.isKeyboard
                ? PianoCopy.goesAwayKeyboard
                : PianoCopy.goesAwayMicrophone,
          ),
          key: const Key('piano-goes-away'),
          style: _small,
        ),
      if (keyboard != null) ...[
        if (keyboard.status.value == MidiKeyboardStatus.unavailable)
          _p(_t(MidiKeyboardCopy.unavailable), style: _small),
        _button(
          'piano-connect',
          _t(PianoCopy.connect),
          () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => MidiKeyboardScreen(
                keyboard: keyboard,
                bluetooth: widget.bluetooth,
              ),
            ),
          ),
          quiet: true,
        ),
      ],
    ];
  }

  String _state(_Choice choice) {
    if (!choice.input.isKeyboard) {
      return _t(
        _single == null ? PianoCopy.microphoneNot : PianoCopy.microphoneHow,
      );
    }
    final source = choice.source;
    if (source == null) return _t(PianoCopy.notConnected);
    final how = _t(
      choice.input == PianoInput.cable
          ? MidiKeyboardCopy.byCable
          : MidiKeyboardCopy.byBluetooth,
    );
    return source.name.isEmpty ? how : '$how · ${source.name}';
  }

  List<Widget> _startPart() {
    final tempo = _task.tempo;
    final inUse = _inUse;
    return [
      if (tempo != null)
        Padding(
          padding: const EdgeInsets.only(top: OstinatoSpace.md),
          child: Wrap(
            spacing: OstinatoSpace.sm,
            children: [
              for (final bpm in {
                if (widget.test == null) tempo.open,
                tempo.target,
              })
                ChoiceChip(
                  key: Key('piano-tempo-$bpm'),
                  label: Text('♩=$bpm'),
                  selected: _bpm == bpm,
                  onSelected: (_) {
                    unawaited(_listen.stop());
                    setState(() => _bpm = bpm);
                  },
                ),
            ],
          ),
        ),
      if (inUse != null && inUse.input.isKeyboard) ...[
        if (tempo != null && _oneRun)
          _p(_t(PianoCopy.clickMicrophone), style: _small)
        else if (tempo != null)
          textSwitchTile(
            context,
            key: const Key('piano-click'),
            contentPadding: EdgeInsets.zero,
            value: _click,
            onChanged: (v) => setState(() => _click = v),
            title: Text(_t(PianoCopy.click), style: _body),
            subtitle: Text(
              _t(_click ? PianoCopy.clickMicrophone : PianoCopy.noClick),
              style: _small,
            ),
          )
        else
          _p(_t(PianoCopy.noClick), style: _small),
      ] else if (inUse != null)
        _p(
          _t(tempo == null ? PianoCopy.firstCounts : PianoCopy.micClick),
          key: const Key('piano-mic-how'),
          style: _small,
        ),
      if (widget.test != null)
        _p(
          _t(PianoCopy.oneTry),
          key: const Key('piano-one-try'),
          style: _small,
        ),
      _button(
        'piano-start',
        localized(context, 'Start', 'Başlat'),
        inUse == null || (_keys?.closing ?? false)
            ? null
            : () => unawaited(_start()),
      ),
    ];
  }

  List<Widget> _listening(KeyRunReport line) {
    final bars = barCountOf(line);
    final played = pianoLineSound(line, _bpm).bars;
    return [
      if (_listen.busy)
        _button(
          'piano-listen-stop',
          _t(ReferenceCopy.stop),
          () => unawaited(_listen.stop()),
          quiet: true,
        )
      else
        _button(
          'piano-listen',
          _t(ReferenceCopy.listenAt, {'v0': _bpm}),
          (_keys?.closing ?? false) ? null : () => unawaited(_play()),
          quiet: true,
        ),
      if (_listen.state == ReferenceListenState.unavailable)
        _p(_t(ReferenceCopy.unavailable), style: _small, live: true),
      if (played < bars)
        _p(
          _t(ReferenceCopy.truncated, {'v0': played, 'v1': bars}),
          style: _small,
        ),
      _soundOrigin(),
    ];
  }

  Widget _soundOrigin() => _p(
    _t(switch (_task.sound) {
      PianoSound.synthesized => PianoCopy.soundSynth,
      PianoSound.recorded => PianoCopy.soundSample,
    }),
    key: const Key('piano-sound'),
    style: _small,
  );

  List<Widget> _running() {
    final keys = _keys;
    final byKeys = keys != null && keys.busy;
    final free = byKeys && keys.phase == PianoKeyPhase.running && !_clicks;
    // Beats of the count-in that are still to come.
    final left = byKeys
        ? (keys.beat == null ? null : -keys.beat!)
        : _micRuns && _mic!.beat.countInRemaining > 0
        ? _mic!.beat.countInRemaining
        : null;
    final counting =
        !free && (left != null && left > 0 || !byKeys && !_micPlays);
    return [
      if (_ran case final ran?)
        _p(
          _t(PianoCopy.inUse, {'v0': _name(ran)}),
          key: const Key('piano-in-use'),
          style: _small,
        ),
      _p(
        free
            ? _t(PianoCopy.freePlaying)
            : counting || left == null && byKeys
            ? _t(PianoCopy.countIn, {'v0': left ?? '…'})
            : _t(PianoCopy.playing),
        key: const Key('piano-status'),
        style: _heading,
      ),
      if (_waitsFor case final note?) ...[
        _p(
          _t(PianoCopy.waiting, {'v0': _noteName(note)}),
          key: const Key('piano-waiting'),
        ),
        PracticeWaitHelp(c: _mic!),
      ],
      if (free) _button('piano-done', _t(PianoCopy.done), keys.finish),
      _button(
        'piano-stop',
        localized(context, 'Stop', 'Durdur'),
        _opening && !_micRuns && !byKeys ? null : _stop,
        quiet: true,
      ),
    ];
  }

  bool get _clicks => _click && _task.tempo != null;
  bool get _micPlays =>
      _mic?.phase == PracticePhase.running &&
      (_task.tempo == null || _mic!.beat.countInRemaining <= 0);

  /// Without a tempo the microphone run stays at a note until it is right or
  /// skipped.
  int? get _waitsFor =>
      _micRuns && _task.tempo == null ? _mic!.heldEvent : null;

  /// Why the last run gave nothing, or what it gave.
  List<Widget> _outcome() {
    final ran = _ran;
    if (ran == null) {
      return [
        if (_tried != null)
          _p(
            _t(
              widget.test == null
                  ? PianoCopy.readingNotCounted
                  : PianoCopy.testNotCounted,
            ),
            key: const Key('piano-failure'),
            live: true,
          ),
      ];
    }
    final UiCopy? failure;
    if (ran.input.isKeyboard) {
      if (_tried != null && (_keys?.nothingPlayed ?? false)) {
        return [
          _p(
            _t(
              widget.test == null
                  ? PianoCopy.readingNotCounted
                  : PianoCopy.testNotCounted,
            ),
            key: const Key('piano-failure'),
            live: true,
          ),
        ];
      }
      failure = switch (_keys?.failure) {
        null => null,
        PianoKeyFailure.keyboardLost => PianoCopy.keyboardLost,
        PianoKeyFailure.microphone => PianoCopy.noMicrophoneClick,
        PianoKeyFailure.other => PianoCopy.interrupted,
      };
    } else {
      failure = switch (_mic?.phase) {
        PracticePhase.failed when _mic!.failure == 'permission' =>
          PianoCopy.noMicrophone,
        PracticePhase.failed || PracticePhase.paused => PianoCopy.interrupted,
        _ => null,
      };
    }
    if (failure != null) {
      return [
        _p(
          _t(switch (failure) {
            _ when widget.test == null => failure,
            PianoCopy.keyboardLost => failure,
            PianoCopy.interrupted => PianoCopy.testNotCounted,
            _ => PianoCopy.testMicrophone,
          }),
          key: const Key('piano-failure'),
          live: true,
        ),
        if (widget.test != null && failure == PianoCopy.keyboardLost)
          _p(_t(PianoCopy.testNotCounted)),
        if (widget.reading != null) _p(_t(PianoCopy.readingNotCounted)),
        if (failure == PianoCopy.noMicrophone ||
            failure == PianoCopy.noMicrophoneClick)
          _button(
            'piano-settings',
            _t(HearingHintCopy.openSettings),
            () => unawaited(widget.openSettings()),
            quiet: true,
          ),
      ];
    }
    final rows = ran.input.isKeyboard ? _keyRows() : _micRows();
    if (rows == null) return const [];
    return [
      Padding(
        padding: const EdgeInsets.only(top: OstinatoSpace.md),
        child: GlassCard(
          key: const Key('piano-result'),
          padding: const EdgeInsets.all(OstinatoSpace.mdPlus),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(_t(PianoCopy.resultTitle), style: _heading),
              ),
              if ((widget.test == null ? null : _tried?.passed)
                  case final passed?)
                _p(
                  _t(
                    passed ? TestFlowCopy.partPassed : TestFlowCopy.partNotYet,
                  ),
                  key: const Key('piano-test-verdict'),
                  style: _heading,
                ),
              if (widget.test != null && _tried?.passed == false)
                if (_task.lesson.practice.pass.text case final rule?)
                  _p(rule.of(context), key: const Key('piano-pass-rule')),
              ...rows,
              _p(
                _t(PianoCopy.marks),
                key: const Key('piano-marks'),
                style: _small,
              ),
              _soundOrigin(),
              if (widget.reading != null && _tried != null)
                if (_tried!.passed == null)
                  _p(
                    _t(PianoCopy.readingNotCounted),
                    key: const Key('piano-failure'),
                  ),
              if (widget.test == null)
                _p(_t(PianoCopy.notSaved), style: _small),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _judgedBy(String name) => _p(
    _t(PianoCopy.judgedBy, {'v0': name}),
    key: const Key('piano-judged-by'),
    style: _body.copyWith(fontWeight: FontWeight.w600),
  );

  List<Widget>? _keyRows() {
    final r = _keys?.result;
    if (r == null) return null;
    Widget? share(UiCopy copy, ({int right, int judged})? v) =>
        v == null ? null : _p(_t(copy, {'v0': v.right, 'v1': v.judged}));
    return [
      _judgedBy(
        _name((
          input: r.source.bluetooth ? PianoInput.bluetooth : PianoInput.cable,
          source: r.source,
        )),
      ),
      _p(_t(PianoCopy.rightKeys, {'v0': r.hits, 'v1': r.notes})),
      if (r.extra > 0) _p(_t(PianoCopy.extraKeys, {'v0': r.extra})),
      ?share(PianoCopy.together, r.together),
      ?share(PianoCopy.lengths, r.lengths),
      ?share(PianoCopy.onTime, r.onTime),
      if (!r.withClick)
        _p(_t(PianoCopy.noClick), style: _small)
      else if (!r.timingKnown)
        _p(
          _t(MidiKeyboardCopy.timingNotJudged),
          key: const Key('piano-timing-not-judged'),
          style: _small,
        ),
      _p(_t(PianoCopy.notJudgedKeyboard), style: _small),
    ];
  }

  List<Widget>? _micRows() {
    final s = _mic?.phase == PracticePhase.finished ? _mic!.summary : null;
    if (s == null) return null;
    final judged = s.correct + s.different;
    return [
      _judgedBy(_name((input: PianoInput.microphone, source: null))),
      _p(
        _t(widget.test == null ? PianoCopy.heard : PianoCopy.testHeard, {
          'v0': judged,
          'v1': judged + s.unheard,
        }),
      ),
      if (judged > 0)
        _p(
          _t(PianoCopy.rightKeys, {
            'v0': s.correct,
            // A test asks for the share of all notes.
            'v1': widget.test == null ? judged : judged + s.unheard,
          }),
        ),
      if (s.different > 0) _p(_t(PianoCopy.otherNotes, {'v0': s.different})),
      if (s.unheard > 0) _p(_t(PianoCopy.heardTip)),
      if (_task.tempo == null) _p(_t(PianoCopy.firstCounts), style: _small),
      if (_tuning case final tuning?)
        _p(
          _t(PianoTuningCopy.judgedByTuning, {'v0': signedCents(tuning.cents)}),
          key: const Key('piano-judged-by-tuning'),
          style: _small,
        ),
      _p(_t(PianoCopy.notJudgedMicrophone), style: _small),
    ];
  }

  // The line -----------------------------------------------------------------

  /// ✓ right · ◆ another note · ◯ not played or not heard. Null: nothing to
  /// say about it (yet).
  (String, UiCopy)? _markOf(int note) {
    final ran = _ran;
    if (ran == null) return null;
    if (ran.input.isKeyboard) {
      return switch (_keys?.live?.notes[note].status) {
        KeyNoteStatus.hit => ('✓', PianoCopy.noteRight),
        KeyNoteStatus.missing => ('◯', PianoCopy.noteMissed),
        KeyNoteStatus.pending || null => null,
      };
    }
    // Only a finished or running line; a stopped one says nothing.
    if (!_micRuns && _mic?.phase != PracticePhase.finished) return null;
    return switch (_mic?.marks[note]?.mark) {
      PracticeMark.correct => ('✓', PianoCopy.noteRight),
      PracticeMark.differentNote => ('◆', PianoCopy.noteOther),
      PracticeMark.couldNotHear => ('◯', PianoCopy.noteUnheard),
      PracticeMark.pending || null => null,
    };
  }

  String _noteName(int i) => musicPitch(context, _names[i]);

  TextStyle get _mono => monoText(
    size: OstinatoType.body,
    color: OstinatoPalette.of(context).textMono,
  );

  Widget _note(int i) {
    final name = _noteName(i);
    final (sign, words) = _markOf(i) ?? (null, null);
    return Text(
      sign == null ? name : '$name $sign',
      key: Key('piano-note-$i'),
      semanticsLabel: words == null ? null : _t(words, {'v0': name}),
      style: _mono,
    );
  }

  /// Keys pressed together stand together with a plus between them; then how
  /// many beats they last, unless it is one.
  Widget _step(PianoStep step) {
    final beats = beatsText(step.beats);
    // Keys looked for one by one have no length.
    final length = beats == '1' || _anyHand ? '' : ' · $beats';
    if (step.notes.isEmpty) return Text('–$length', style: _mono);
    return Wrap(
      children: [
        for (final (k, i) in step.notes.indexed) ...[
          if (k > 0) Text(' + ', style: _mono),
          _note(i),
        ],
        if (length.isNotEmpty) Text(length, style: _mono),
      ],
    );
  }

  /// Keys looked for one by one in a test: no beat and no hand is asked for.
  bool get _anyHand => widget.test != null && _task.tempo == null;

  /// The bar that sounds now; null outside a run.
  int? get _barNow {
    if (!_busy) return null;
    final keys = _keys;
    // The microphone run counts its beats from the first click.
    final beat = keys != null && keys.busy
        ? keys.beat
        : _mic == null
        ? null
        : _mic!.beat.beat - (_mic!.plan?.countInBeats ?? _line!.beatsPerBar);
    return math.max(0, beat ?? 0) ~/ _line!.beatsPerBar;
  }

  List<Widget> _lineView(KeyRunReport line) {
    final hands = {for (final n in line.notes) n.leftHand};
    final notation = _task.notation;
    // In a lead sheet the person finds the bass key from the symbol.
    final hidden =
        notation != null && notation.chords.isNotEmpty && _tried == null;
    final staff = [
      if (hidden)
        _p(
          _t(PianoCopy.chordHint, {
            'v0': musicPitch(context, 'G2'),
            'v1': musicPitch(context, 'F3'),
          }),
          key: const Key('piano-chord-hint'),
          style: _small,
        ),
      if (notation != null)
        PianoStaff(
          key: const Key('piano-staff'),
          notation: notation,
          bar: _barNow,
          leftHidden: hidden,
        ),
    ];
    // Reading is the task: the names come after the run.
    if (notation != null && _tried == null) return staff;
    // No key on the first beat, but one later in that bar.
    final first = line.notes
        .map((n) => n.startBeat)
        .fold(double.infinity, math.min);
    final pickup =
        notation?.hasPickup ?? (first > 0 && first < line.beatsPerBar);
    return [
      ...staff,
      _p(
        _t(_anyHand ? PianoCopy.eitherHand : PianoCopy.lengthsKey),
        key: const Key('piano-lengths-key'),
        style: _small,
      ),
      for (var bar = 0; bar < barCountOf(line); bar++) ...[
        _title(pianoBarName(context, bar, pickup: pickup)),
        for (final left in [false, true])
          if (hands.contains(left)) ...[
            if (!_anyHand)
              _p(
                _t(left ? PianoCopy.leftHand : PianoCopy.rightHand),
                style: _small,
              ),
            Wrap(
              spacing: OstinatoSpace.md,
              children: [
                for (final step in pianoSteps(line, bar, left: left))
                  _step(step),
              ],
            ),
          ],
      ],
    ];
  }
}
