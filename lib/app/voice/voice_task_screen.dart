import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;

import '../account_connection.dart';
import '../app_locale.dart';
import '../app_theme.dart';
import '../audio/mic_permission_gate.dart';
import '../crash_report/crash_report_restriction.dart';
import '../bidi_notation.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/text_row.dart';
import '../design/widgets.dart';
import '../drill/drill_copy.dart';
import '../practice/loop/reference_copy.dart';
import '../practice/loop/reference_listen.dart';
import '../tuner/tuner_copy.dart';
import '../tuner/tunings.dart' show midiNoteName;
import '../ui_copy.dart';
import 'voice_age.dart';
import 'voice_copy.dart';
import 'voice_gate.dart';
import 'voice_key.dart';
import 'voice_judge.dart';
import 'voice_line.dart';
import 'voice_parts_copy.dart';
import 'voice_range.dart';
import 'voice_rules.dart';
import 'voice_session.dart';
import 'voice_staff.dart';
import 'voice_state.dart';
import 'voice_store.dart';
import 'voice_task.dart';
import 'voice_tracker.dart';

/// In the learner's language: `B3 (H3)` where B is called H.
String _noteName(BuildContext context, int midi) =>
    musicPitch(context, midiNoteName(midi));

/// The voice screen of one sung lesson (O2-155): the safety gate, the sample,
/// the pitch line and the question after singing. Pops a [VoiceOutcome].
class VoiceTaskScreen extends StatefulWidget {
  const VoiceTaskScreen({
    super.key,
    required this.task,
    required this.stopSignalsPassed,
    this.questionsLeft = false,
    this.session,
    this.port,
  });

  final VoiceTask task;

  /// Question 3: the drill on the stop signals has been passed.
  final bool stopSignalsPassed;

  /// The lesson also has questions that are not passed: going on without
  /// singing leaves them.
  final bool questionsLeft;

  /// Tests bring their own; the screen disposes it.
  final VoiceSession? session;
  final ReferencePlaybackPort? Function(BuildContext context)? port;

  @override
  State<VoiceTaskScreen> createState() => _VoiceTaskScreenState();
}

class _VoiceTaskScreenState extends State<VoiceTaskScreen> {
  VoiceSession? _session;
  VoiceSession get _s => _session!;
  VoiceTask get _task => widget.task;

  /// The one note that was not easy is being chosen.
  bool _choosing = false;

  /// The note on the picker (own pitch) or on the way out (measuring).
  int? _note;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_session != null) return;
    final account = AccountScope.maybeOf(context);
    _session =
        widget.session ??
        VoiceSession(
          task: _task,
          update: VoiceStore(accountUserId: account?.currentUserId).update,
          accountAdult: () => voiceAccountAdult(account?.connection),
          restricted: deviceIsRestricted,
          stopSignalsPassed: widget.stopSignalsPassed,
        );
    _s.addListener(_changed);
    unawaited(_s.load());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _s
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  String _t(UiCopy copy, [Map<String, Object?> values = const {}]) =>
      uiText(context, copy, values: values);

  ReferencePlaybackPort? get _port =>
      (widget.port ?? ReferenceRoutePort.of)(context);

  TextStyle get _body => hankenText(size: OstinatoType.body, height: 1.45);
  TextStyle get _small => hankenText(
    size: OstinatoType.captionPlus,
    color: OstinatoPalette.of(context).textMuted,
    height: 1.4,
  );

  /// [live]: a screen reader says it by itself. Never while the microphone is
  /// open: the reader's voice would be heard as the person's.
  Widget _p(String text, {Key? key, TextStyle? style, bool live = false}) =>
      Padding(
        padding: const EdgeInsets.only(top: OstinatoSpace.sm),
        child: Semantics(
          liveRegion: live,
          child: Text(text, key: key, style: style ?? _body),
        ),
      );

  Widget _button(String key, String label, VoidCallback? onPressed) => Padding(
    padding: const EdgeInsets.only(top: OstinatoSpace.sm),
    child: SizedBox(
      width: double.infinity,
      child: FilledButton(
        key: Key(key),
        onPressed: onPressed,
        child: Text(label, textAlign: TextAlign.center),
      ),
    ),
  );

  Widget _quiet(String key, String label, VoidCallback? onPressed) => Padding(
    padding: const EdgeInsets.only(top: OstinatoSpace.sm),
    child: SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        key: Key(key),
        onPressed: onPressed,
        child: Text(label, textAlign: TextAlign.center),
      ),
    ),
  );

  String _when(DateTime t) {
    final l = MaterialLocalizations.of(context);
    final local = t.toLocal();
    return '${l.formatMediumDate(local)}, '
        '${l.formatTimeOfDay(TimeOfDay.fromDateTime(local), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}';
  }

  void _leave(VoiceOutcome outcome) => Navigator.of(context).pop(outcome);

  Future<void> _sing() =>
      MicPermissionGate.startAfterPermission(context, (action) async {
        _s.withoutMic = false;
        if (_s.tracker.isActive || !await _s.open()) {
          action?.retire();
          return;
        }
        await _s.listen.stop();
        _s.beginRun();
        await _s.tracker.start(
          countIn: _s.countIn,
          length: _s.length,
          click: _s.click,
          captureAction: action,
        );
      });

  Future<void> _singWithoutMic() async {
    _s.withoutMic = true;
    await _s.open();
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
                    _task.part?.piece?.title.of(context) ??
                        (_task.part == null
                            ? _task.lesson.title.of(context)
                            : _t(_task.part!.title)),
                    style: hankenText(
                      size: OstinatoType.titlePlus,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            ..._content(),
          ],
        ),
      ),
    );
  }

  List<Widget> _content() {
    if (_s.unreadable) {
      return [
        _p(_t(VoiceCopy.unreadable), key: const Key('voice-unreadable')),
        ..._without(),
      ];
    }
    if (_s.state == null) return const [];
    if (_s.singing) return _running();
    if (_s.asking) return _question();
    final gate = _s.gate;
    return switch (gate.step) {
      VoiceGateStep.askFeeling => _question(),
      VoiceGateStep.askAge => [
        _p(_t(VoiceCopy.askAge, {'v0': kVoiceMinimumAge})),
        _p(_t(VoiceCopy.ageKept), style: _small),
        _button('voice-yes', _t(VoiceCopy.yes), () => _s.setAdult(true)),
        _quiet('voice-no', _t(VoiceCopy.no), () => _s.setAdult(false)),
        ..._without(),
      ],
      VoiceGateStep.underAge => [
        _p(
          _t(VoiceCopy.underAge, {'v0': kVoiceMinimumAge}),
          key: const Key('voice-under-age'),
          live: true,
        ),
        if (_s.canUndo) _quiet('voice-undo', _t(VoiceCopy.undo), _s.undo),
        ..._without(),
      ],
      VoiceGateStep.intro => [
        _p(_t(VoiceCopy.safetyV1), key: const Key('voice-intro')),
        if (gate.doctorList) _p(_t(VoiceCopy.doctorList)),
        _button(
          'voice-intro-read',
          _t(gate.doctorList ? VoiceCopy.introNone : VoiceCopy.introRead),
          _s.readIntro,
        ),
        ..._without(),
      ],
      VoiceGateStep.askDay => [
        _p(_t(VoiceCopy.askDay)),
        _button('voice-yes', _t(VoiceCopy.yes), () => _s.answerDay(true)),
        _quiet('voice-no', _t(VoiceCopy.noOrUnsure), () => _s.answerDay(false)),
        ..._without(),
      ],
      VoiceGateStep.closed ||
      VoiceGateStep.blockRest ||
      VoiceGateStep.dayDone ||
      VoiceGateStep.weekDone ||
      VoiceGateStep.edgeTomorrow => _closed(gate),
      VoiceGateStep.stopSignalsFirst => _first(VoiceCopy.signalsFirst),
      VoiceGateStep.needsPitch => _first(VoiceCopy.needsPitch),
      VoiceGateStep.needsRange => _first(VoiceCopy.needsRange, {
        'v0': kVoiceRangeFresh.inDays,
      }),
      VoiceGateStep.open => _open(),
    };
  }

  List<Widget> _first(UiCopy copy, [Map<String, Object?> values = const {}]) =>
      [_p(_t(copy, values), key: const Key('voice-first')), ..._without()];

  /// Always offered; the lesson counts as done, after its questions if it has
  /// any.
  List<Widget> _without() => [
    _quiet(
      'voice-without',
      _t(VoiceCopy.withoutSinging),
      () => _leave(VoiceOutcome.withoutSinging),
    ),
    _p(
      _t(
        widget.questionsLeft
            ? VoiceCopy.withoutNoteQuestions
            : VoiceCopy.withoutNote,
      ),
      key: const Key('voice-without-note'),
      style: _small,
    ),
  ];

  List<Widget> _closed(VoiceGate gate) => [
    ..._after(),
    _p(
      _t(VoiceCopy.closedUntil, {'v0': _when(gate.until!)}),
      key: const Key('voice-closed'),
      live: true,
    ),
    if (_s.feeling == null && _s.canUndo)
      _quiet('voice-undo', _t(VoiceCopy.undo), _s.undo),
    _p(_t(VoiceCopy.restHow)),
    if (gate.step == VoiceGateStep.closed) ...[
      // Only a short rest is followed by one more try.
      if (gate.until!.difference(_s.clock()) <= kVoiceTightRest)
        _p(_t(VoiceCopy.easierAfter)),
      _p(_t(VoiceCopy.seeDoctor)),
    ],
    if (!_s.sungWell) ..._without(),
  ];

  /// What the last run gave, and the way out.
  List<Widget> _after() {
    final felt = _s.feeling;
    if (felt == null) return const [];
    final total = _s.total;
    return [
      if (_s.sungWell) ...[
        // Where no note could be measured there is nothing to say about one.
        if (total != null &&
            !total.enough &&
            (total.notMeasured == 0 || total.sung > 0))
          _p(
            _t(VoiceCopy.notEnough),
            key: const Key('voice-result'),
            live: true,
          )
        else if (total != null && total.enough) ...[
          _p(
            _t(
              total.notMeasured == 0
                  ? VoiceCopy.matched
                  : VoiceCopy.measuredMatched,
              {'v0': total.matched, 'v1': total.judged},
            ),
            key: const Key('voice-result'),
            live: true,
          ),
          // A goal that holds notes without a measurement gets no verdict.
          if (_task.part == null && total.notMeasured == 0)
            _p(_t(total.passed ? VoiceCopy.passed : VoiceCopy.again)),
        ],
        if (total != null && total.notMeasured > 0) ..._marks(total),
        if (_task.part case final part?)
          _p(
            _t(
              _s.partPassed
                  ? part.ownWord || _s.keptOnMarks
                        ? VoicePartsCopy.keptOwnWord
                        : VoicePartsCopy.kept
                  : !part.ownWord && _s.withoutMic
                  ? VoicePartsCopy.needsMic
                  : !_s.canPassToday
                  ? VoicePartsCopy.blockedToday
                  : !part.ownWord && _s.onOwnWord && _s.marksCanPass
                  ? VoicePartsCopy.markToKeep
                  : VoicePartsCopy.notYet,
            ),
            key: const Key('voice-part-result'),
            live: true,
          ),
        if (_task.kind == VoiceTaskKind.slides && _s.cracks == 1)
          _p(_t(VoiceCopy.crackHint)),
        if (_s.saved case final note?)
          _p(
            _t(VoiceCopy.savedHere, {'v0': _noteName(context, note)}),
            key: const Key('voice-saved'),
          ),
        if (_s.heardTooFew) _p(_t(VoiceCopy.heardTooFew)),
      ],
      if (_s.sungWell)
        _button(
          'voice-done',
          localized(context, 'Done', 'Bitti'),
          () => _leave(VoiceOutcome.sung),
        ),
      if (_s.canUndo) _quiet('voice-undo', _t(VoiceCopy.undo), _s.undo),
    ];
  }

  /// The notes without a measurement, for the person to mark.
  List<Widget> _marks(VoiceResult total) {
    final open = [
      for (final (i, n) in total.notes.indexed)
        if (n.result == VoiceNoteResult.notMeasured) i,
    ];
    final own = _s.marked.length;
    final all = own == open.length;
    return [
      _p(
        _t(VoiceCopy.notMeasured, {'v0': open.length}),
        key: const Key('voice-not-measured'),
        live: true,
      ),
      Wrap(
        spacing: OstinatoSpace.sm,
        children: [
          for (final i in open)
            FilterChip(
              key: Key('voice-mark-$i'),
              label: Text(
                _s.placeOf(i),
                semanticsLabel: _t(VoiceCopy.markNote, {'v0': _s.placeOf(i)}),
              ),
              selected: _s.marked.contains(i),
              onSelected: (yes) => _s.mark(i, yes),
            ),
        ],
      ),
      if (open.length > 1)
        _quiet(
          'voice-mark-all',
          _t(all ? VoiceCopy.unmarkAll : VoiceCopy.markAll),
          () => _s.markAll(!all),
        ),
      _p(
        _t(VoiceCopy.ownMarks, {'v0': own, 'v1': open.length}),
        key: const Key('voice-own-marks'),
        style: _small,
      ),
    ];
  }

  List<Widget> _question() => [
    if (_choosing) ...[
      _p(_t(VoiceCopy.whichNote)),
      Wrap(
        spacing: OstinatoSpace.sm,
        children: [
          for (final note in _s.sungPitches)
            OutlinedButton(
              key: Key('voice-note-$note'),
              onPressed: () {
                _choosing = false;
                _s.answer(VoiceFeeling.oneNote, note: note);
              },
              child: Text(_noteName(context, note)),
            ),
        ],
      ),
      _quiet(
        'voice-choose-back',
        localized(context, 'Back', 'Geri'),
        () => setState(() => _choosing = false),
      ),
    ] else ...[
      _p(_t(VoiceCopy.askFeeling), key: const Key('voice-feeling'), live: true),
      for (final (feeling, copy) in const [
        (VoiceFeeling.easy, VoiceCopy.feltEasy),
        (VoiceFeeling.oneNote, VoiceCopy.feltOneNote),
        (VoiceFeeling.tight, VoiceCopy.feltTight),
        (VoiceFeeling.tired, VoiceCopy.feltTired),
        (VoiceFeeling.sign, VoiceCopy.feltSign),
      ])
        _quiet('voice-felt-${feeling.name}', _t(copy), () {
          final notes = _s.sungPitches;
          if (feeling == VoiceFeeling.oneNote && notes.length > 1) {
            setState(() => _choosing = true);
          } else {
            _s.answer(feeling, note: notes.firstOrNull);
          }
        }),
    ],
  ];

  // The open task ------------------------------------------------------------

  List<Widget> _safety() => [
    for (final code in _task.rules.shortTexts)
      _p(
        _t(switch (code) {
          'V2' when _task.rules.isRangeWork => VoiceCopy.safetyV2Range,
          'V2' => VoiceCopy.safetyV2,
          'V3' when _task.rules.isRangeWork => VoiceCopy.safetyV3Range,
          'V3' => VoiceCopy.safetyV3,
          'V4' => VoiceCopy.safetyV4,
          _ => VoiceCopy.safetyV5,
        }),
        key: Key('voice-safety-$code'),
      ),
  ];

  List<Widget> _open() {
    final after = _after();
    return [
      ...after,
      ..._safety(),
      ..._task.kind == VoiceTaskKind.measure ? _measureStart() : _start(),
      if (!_s.sungWell) ..._without(),
    ];
  }

  List<Widget> _start() {
    final plan = _s.plan;
    switch (_s.fit?.kind) {
      case VoicePlanKind.waitForPitch:
        return [_p(_t(VoiceCopy.needsPitch), key: const Key('voice-first'))];
      case VoicePlanKind.waitForRange:
        return [
          _p(
            _t(VoiceCopy.needsRange, {'v0': kVoiceRangeFresh.inDays}),
            key: const Key('voice-first'),
          ),
        ];
      case VoicePlanKind.listenOnly:
        return [
          _p(_t(VoiceCopy.tooWide), key: const Key('voice-too-wide')),
          _line(),
          ..._sample(),
        ];
      case _:
    }
    final slides = _task.kind == VoiceTaskKind.slides;
    if (slides && _s.state!.slidesToday(_s.clock()) >= kVoiceSlidesPerDay) {
      return [_p(_t(VoiceCopy.noMoreSlides), key: const Key('voice-first'))];
    }
    return [
      _p(_taskText()),
      // After a run with the microphone its result says it.
      if (!_s.canPassToday && !_s.partPassed && (!_s.sungWell || _s.withoutMic))
        _p(
          _t(VoicePartsCopy.blockedToday),
          key: const Key('voice-part-blocked'),
        ),
      ..._window(),
      if (plan != null) ...[
        _p(_t(VoiceCopy.ownOctave), style: _small),
        if (plan.kind == VoicePlanKind.part)
          _p(
            _t(VoiceCopy.partSung, {
              'v0': plan.sungPhrases.length,
              'v1': plan.phrases.length,
            }),
          ),
        if (plan.movedPhrases.isNotEmpty) _p(_t(VoiceCopy.octaveMoved)),
        _line(),
        _tempo(),
      ],
      ..._task.kind == VoiceTaskKind.read ? _reading() : _sample(),
      ..._second(),
      // With a second voice the microphone stays off.
      if (_task.part?.backing == null) ..._mic(),
    ];
  }

  /// A new line is not played before the try: only do, and the line before.
  List<Widget> _reading() => [
    _quiet(
      'voice-hear-do',
      _t(VoiceCopy.hearDo),
      _s.listen.busy ? null : () => unawaited(_s.play(_port, _s.home)),
    ),
    if (_s.canCompare)
      _quiet(
        'voice-hear-tried',
        _t(VoiceCopy.hearTried),
        _s.listen.busy ? null : () => unawaited(_s.play(_port, _s.tried)),
      ),
    if (_s.listen.state == ReferenceListenState.unavailable)
      _p(_t(ReferenceCopy.unavailable), style: _small),
  ];

  String _taskText() => switch (_task.kind) {
    _ when _task.part != null => _t(_task.part!.text),
    VoiceTaskKind.hums => _t(VoiceCopy.humsTask),
    VoiceTaskKind.speaking => _t(VoiceCopy.speakingTask),
    VoiceTaskKind.slides => _t(VoiceCopy.slidesTask),
    VoiceTaskKind.free => _t(VoiceCopy.freeTask),
    _ => _task.lesson.practice.task.of(context),
  };

  /// The start with the microphone, or what is offered instead of it.
  List<Widget> _mic() {
    final phase = _s.tracker.phase;
    final failure = switch (phase) {
      VoicePhase.permissionDenied => VoiceCopy.micDenied,
      VoicePhase.permissionDeniedPermanent => TunerCopy.phaseDeniedPermanent,
      VoicePhase.unsupportedInput => VoiceCopy.noMic,
      VoicePhase.unavailable => TunerCopy.phaseUnavailable,
      _ => null,
    };
    final pitch =
        _task.kind == VoiceTaskKind.hums ||
        _task.kind == VoiceTaskKind.speaking;
    return [
      if (failure != null) ...[
        _p(_t(failure), key: const Key('voice-no-mic'), live: true),
        if (phase == VoicePhase.permissionDeniedPermanent)
          TextButton(
            onPressed: openAppSettings,
            child: Text(_t(TunerCopy.openSettings)),
          ),
      ],
      if (_task.compares)
        _p(
          _t(VoiceCopy.measuresSome),
          key: const Key('voice-measures-some'),
          style: _small,
        ),
      if (_s.resting) _p(_t(VoiceCopy.fastRest)),
      _button(
        'voice-start',
        _t(VoiceCopy.start),
        _s.resting || !_s.tracker.canStart ? null : () => unawaited(_sing()),
      ),
      _p(_t(TunerCopy.privacy), style: _small),
      if (pitch && (failure != null || _s.heardTooFew || _s.withoutMic))
        ..._picker()
      else
        _quiet(
          'voice-no-mic-start',
          _t(VoiceCopy.withoutMic),
          _s.resting
              ? null
              : pitch
              ? () => setState(() => _s.withoutMic = true)
              : () => unawaited(_singWithoutMic()),
        ),
    ];
  }

  /// The own pitch by ear: hear a note, go lower or higher, take it.
  List<Widget> _picker() {
    final note = _note ?? 52;
    void move(int by) {
      final next = (note + by).clamp(33, 72);
      setState(() => _note = next);
      unawaited(_s.play(_port, [(at: 0, midi: next.toDouble(), seconds: 1.5)]));
    }

    return [
      _p(_t(VoiceCopy.choosePitch)),
      _p(_noteName(context, note), key: const Key('voice-picked')),
      Wrap(
        spacing: OstinatoSpace.sm,
        children: [
          OutlinedButton(
            key: const Key('voice-lower'),
            onPressed: () => move(-1),
            child: Text(_t(DrillCopy.lower)),
          ),
          OutlinedButton(
            key: const Key('voice-hear'),
            onPressed: () => move(0),
            child: Text(_t(VoiceCopy.sample)),
          ),
          OutlinedButton(
            key: const Key('voice-higher'),
            onPressed: () => move(1),
            child: Text(_t(DrillCopy.higher)),
          ),
        ],
      ),
      _button(
        'voice-use',
        _t(VoiceCopy.useNote),
        () => unawaited(_s.choosePitch(note)),
      ),
      if (_s.saved case final saved?) ...[
        _p(
          _t(VoiceCopy.savedHere, {'v0': _noteName(context, saved)}),
          key: const Key('voice-saved'),
        ),
        _button(
          'voice-done',
          localized(context, 'Done', 'Bitti'),
          () => _leave(VoiceOutcome.withoutSinging),
        ),
      ],
    ];
  }

  /// The drone, the chords or the other voice; the microphone is off then.
  List<Widget> _second() {
    final backing = _s.backing;
    if (backing == null || _s.plan == null) return const [];
    return [
      _quiet(
        'voice-hear-both',
        _t(backing.drone ? VoiceCopy.hearDrone : VoiceCopy.hearSecond),
        _s.listen.busy ? null : () => unawaited(_s.hearBoth(_port)),
      ),
      _quiet(
        'voice-with-second',
        _t(backing.drone ? VoiceCopy.singDrone : VoiceCopy.singSecond),
        _s.resting ? null : () => unawaited(_s.singWithSecond(_port)),
      ),
      _p(_t(VoiceCopy.secondNote), style: _small),
    ];
  }

  Widget _tempo() => Padding(
    padding: const EdgeInsets.only(top: OstinatoSpace.sm),
    child: Wrap(
      spacing: OstinatoSpace.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (!_task.fixedTempo)
          OutlinedButton(
            key: const Key('voice-slower'),
            onPressed: _s.canSlower
                ? () => _s.changeTempo(-kVoiceFastStep)
                : null,
            child: Text(_t(DrillCopy.slower)),
          ),
        Text(
          _task.piece.countsDottedQuarters
              ? ltrNotation(context, _task.piece.tempoSign('♩=${_s.tempo}'))
              : '${_s.tempo} BPM',
          key: const Key('voice-bpm'),
          style: _body,
        ),
        if (!_task.fixedTempo)
          OutlinedButton(
            key: const Key('voice-faster'),
            onPressed: _s.canFaster
                ? () => _s.changeTempo(kVoiceFastStep)
                : null,
            child: Text(_t(DrillCopy.faster)),
          ),
        if (_task.hasClick)
          FilterChip(
            key: const Key('voice-click'),
            label: Text(_t(VoiceCopy.click)),
            selected: _s.clickOn,
            onSelected: _s.setClick,
          ),
      ],
    ),
  );

  List<Widget> _sample() {
    if (_s.sample.isEmpty) return const [];
    final listen = _s.listen;
    return [
      if (listen.busy)
        _quiet(
          'voice-sample-stop',
          _t(ReferenceCopy.stop),
          () => unawaited(listen.stop()),
        )
      else
        _quiet(
          'voice-sample',
          _t(VoiceCopy.sample),
          _s.tracker.isActive ? null : () => unawaited(_s.playSample(_port)),
        ),
      _p(
        _t(
          listen.state == ReferenceListenState.unavailable
              ? ReferenceCopy.unavailable
              : ReferenceCopy.synthesized,
        ),
        style: _small,
      ),
      if (_s.sampleCut)
        _p(
          _t(ReferenceCopy.truncated, {
            'v0': _s.sampleBars,
            'v1': _s.score!.barCount,
          }),
          key: const Key('voice-sample-cut'),
          style: _small,
        ),
    ];
  }

  /// The notes to sing; after the run, how many of them matched.
  String _lineInWords() {
    final result = _s.result, plan = _s.plan;
    if (result != null && !_s.singing && !_s.asking) {
      return [
        if (result.judged > 0 || result.notMeasured == 0)
          _t(
            result.notMeasured == 0
                ? VoiceCopy.matched
                : VoiceCopy.measuredMatched,
            {'v0': result.matched, 'v1': result.judged},
          ),
        if (result.notMeasured > 0)
          _t(VoiceCopy.notMeasuredShort, {'v0': result.notMeasured}),
      ].join(' ');
    }
    if (plan == null || _s.isRhythm) return '';
    return [
      for (final i in _s.sungNotes.toList()..sort())
        _noteName(context, plan.notes[i]),
    ].join(', ');
  }

  Widget _line() => Column(
    children: [
      if (_s.interval case final name?)
        _p(
          _t(
            _s.intervalDown ? VoicePartsCopy.intervalDown : VoiceCopy.interval,
            {'v0': name},
          ),
          key: const Key('voice-interval'),
        ),
      if (_s.staffKey case final key?)
        Padding(
          padding: const EdgeInsets.only(top: OstinatoSpace.md),
          child: VoiceStaff(
            key: const Key('voice-staff'),
            score: _s.score!,
            staffKey: key,
            label: _t(VoiceCopy.staffLabel),
          ),
        ),
      _noteLine(),
      // While singing they stand under the notes.
      if (_task.words case final words? when !_s.singing)
        Padding(
          padding: const EdgeInsets.only(top: OstinatoSpace.sm),
          child: Text.rich(
            TextSpan(text: words.verse, locale: words.language),
            key: const Key('voice-words'),
            textAlign: TextAlign.center,
            style: _small,
          ),
        ),
    ],
  );

  Widget _noteLine() => Padding(
    padding: const EdgeInsets.only(top: OstinatoSpace.md),
    child: VoiceLine(
      key: const Key('voice-line'),
      label: _t(VoiceCopy.lineLabel),
      summary: _lineInWords(),
      score: _s.score,
      plan: _s.plan,
      sung: _s.sungNotes,
      bpm: _s.bpm,
      curve: _s.tracker.curve,
      now: _s.secondNow ?? _s.tracker.now,
      running: _s.tracker.isActive || _s.secondNow != null,
      result: _s.result,
      second: _s.secondNotes,
      marks: _task.marks,
      words: _task.words,
      degrees: _task.kind == VoiceTaskKind.line && _s.staffKey == null,
    ),
  );

  /// The clock of the sung task runs. The way to stop is always in sight.
  /// Before and while singing: a long piece is not remembered.
  List<Widget> _window() => [
    if (_task.part?.span != null)
      _p(
        _t(VoicePartsCopy.yourNotes, {
          'v0': [
            for (final n in _s.fit!.notes) _noteName(context, n),
          ].join(', '),
        }),
        key: const Key('voice-pool'),
      ),
    if (_s.ownWindow case final window?)
      _p(
        _t(VoiceCopy.ownWindow, {
          'v0': _noteName(context, window.low),
          'v1': _noteName(context, window.high),
        }),
        key: const Key('voice-window'),
      ),
  ];

  List<Widget> _running() {
    if (_task.kind == VoiceTaskKind.measure) return _measuring();
    final tracker = _s.tracker;
    final active = tracker.isActive;
    final now = tracker.now;
    final counts = switch (_task.kind) {
      VoiceTaskKind.hums => 3,
      VoiceTaskKind.speaking => 5,
      VoiceTaskKind.slides => 4,
      _ => null,
    };
    final onlyHeard =
        active && _s.score != null && now >= 0 && !_s.singsAt(now);
    final hint = tracker.phase != VoicePhase.singing
        ? VoiceCopy.getReady
        : onlyHeard
        ? VoiceCopy.onlyListen
        : _s.score == null && _s.heldFor > kVoiceLongestNote
        ? VoiceCopy.letGo
        : null;
    return [
      _p(_taskText()),
      ..._window(),
      if (_task.items.length > 1)
        _p(
          _t(VoiceCopy.countOf, {'v0': _s.item + 1, 'v1': _task.items.length}),
          key: const Key('voice-item'),
          live: !active,
        ),
      if (_s.score != null || !_s.withoutMic) _line(),
      if (active && hint != null) _p(_t(hint), key: const Key('voice-hint')),
      if (counts != null && !_s.withoutMic) ...[
        _p(
          _t(VoiceCopy.countOf, {'v0': _s.counted, 'v1': counts}),
          key: const Key('voice-count'),
          live: !active,
        ),
        if (_s.cracks == 1) _p(_t(VoiceCopy.crackHint), live: !active),
      ],
      _button(
        'voice-stop',
        _s.withoutMic || _s.score == null
            ? _t(VoiceCopy.finish)
            : localized(context, 'Stop', 'Durdur'),
        () => unawaited(_s.finish(whole: _s.withoutMic)),
      ),
      if (!active) ...[
        if (_s.withSecond)
          _p(
            _t(
              _s.listen.state == ReferenceListenState.unavailable
                  ? ReferenceCopy.unavailable
                  : VoiceCopy.secondNote,
            ),
            style: _small,
          )
        else
          ..._task.kind == VoiceTaskKind.read ? _reading() : _sample(),
        if (_s.withoutMic) ...[
          if (_s.item + 1 < _task.items.length)
            _quiet(
              'voice-next',
              localized(context, 'Continue', 'Devam et'),
              _s.nextItem,
            ),
        ] else
          _button(
            'voice-start',
            _t(VoiceCopy.start),
            tracker.canStart ? () => unawaited(_sing()) : null,
          ),
      ],
    ];
  }

  // Measuring: by the person's own answers, without the microphone -------------

  List<Widget> _measureStart() {
    final state = _s.state!;
    if (state.speakingPitch == null) return _first(VoiceCopy.needsPitch);
    final direction = _s.direction;
    if (direction == null) {
      return [_p(_t(VoiceCopy.measuredToday), key: const Key('voice-first'))];
    }
    return [
      _p(
        _t(
          direction == VoiceDirection.down
              ? VoiceCopy.measureDown
              : VoiceCopy.measureUp,
        ),
      ),
      _button('voice-start', _t(VoiceCopy.start), () async {
        _note = state.speakingPitch;
        if (await _s.open()) unawaited(_hear());
      }),
    ];
  }

  Future<void> _hear() =>
      _s.play(_port, [(at: 0, midi: _note!.toDouble(), seconds: 2)]);

  List<Widget> _measuring() {
    final direction = _s.direction;
    // The answer is just being saved.
    if (direction == null) return const [];
    final step = direction == VoiceDirection.down ? -1 : 1;
    final start = _s.state!.speakingPitch!;
    final note = _note ?? start;
    final last = voiceCap(_s.state!, direction, _s.clock());
    final atEnd = (last - note) * step <= 0;
    return [
      _p(_noteName(context, note), key: const Key('voice-measured-note')),
      _quiet('voice-sample', _t(VoiceCopy.sample), () => unawaited(_hear())),
      _button('voice-note-easy', _t(VoiceCopy.noteEasy), () {
        if (atEnd) {
          unawaited(_s.measured(direction, note));
        } else {
          setState(() => _note = note + step);
          unawaited(_hear());
        }
      }),
      _quiet('voice-note-not-easy', _t(VoiceCopy.noteNotEasy), () {
        unawaited(
          note == start ? _s.finish() : _s.measured(direction, note - step),
        );
      }),
      _quiet(
        'voice-stop',
        localized(context, 'Stop', 'Durdur'),
        () => unawaited(_s.finish(whole: false)),
      ),
      if (_s.listen.state == ReferenceListenState.unavailable)
        _p(_t(ReferenceCopy.unavailable), style: _small),
    ];
  }
}
