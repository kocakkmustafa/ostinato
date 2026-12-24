import 'dart:async';
import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:ostinato/src/rust/api.dart';

import '../account_connection.dart';
import '../app_theme.dart';
import '../curriculum/v1_lesson.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../drill/drill_copy.dart';
import '../drill/drill_generator.dart' show DrillStaff;
import '../drill/drill_screen.dart' show drillNoteName;
import '../drill/drill_staff.dart';
import '../practice/loop/reference_copy.dart';
import '../practice/loop/reference_listen.dart';
import '../retention/weekly_goal.dart';
import '../retention/weekly_goal_store.dart';
import '../ui_copy.dart';
import 'voice_drill.dart';
import 'voice_drill_copy.dart';
import 'voice_tone.dart';

/// The on-screen questions of a voice lesson (O2-158). No microphone. The
/// round and the verdict come from Rust ([VoiceDrillPort]): a round with an
/// answer less careful than the right one is never passed. Pops `true` when a
/// round was passed.
class VoiceDrillScreen extends StatefulWidget {
  const VoiceDrillScreen({
    super.key,
    required this.lesson,
    this.seed,
    this.drill = const RustVoiceDrill(),
    this.port,
  });

  final V1Lesson lesson;

  /// Tests fix the seed; each new set otherwise draws a fresh one.
  final int? seed;
  final VoiceDrillPort drill;
  final ReferencePlaybackPort? Function(BuildContext context)? port;

  @override
  State<VoiceDrillScreen> createState() => _VoiceDrillScreenState();
}

class _VoiceDrillScreenState extends State<VoiceDrillScreen> {
  late int _seed =
      widget.seed ?? DateTime.now().microsecondsSinceEpoch & 0x7fffffff;
  final ReferenceListenController _listen = ReferenceListenController();

  List<VoiceDrillQuestion>? _questions;

  /// The right answers of this round, in question order.
  List<List<int>> _right = const [];
  final List<List<int>> _given = [];
  final List<int> _chosen = [];
  bool _answered = false;
  bool _failed = false;
  bool _everPassed = false;
  VoiceDrillVerdict? _verdict;

  V1Drill get _drill => widget.lesson.practice.drill!;
  int get _needed => voiceDrillNeeds(widget.lesson);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _listen.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final questions = await widget.drill.round(_drill, _seed);
      // Without answers the verdict only names the right ones.
      final empty = await widget.drill.verdict(
        _drill,
        _seed,
        _needed,
        const [],
      );
      if (!mounted) return;
      setState(() {
        _questions = questions;
        _right = [
          for (final r in empty.right) [for (final i in r) i.toInt()],
        ];
        _given.clear();
        _chosen.clear();
        _answered = false;
        _verdict = null;
      });
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _newSet() {
    unawaited(_listen.stop());
    _seed++;
    unawaited(_load());
  }

  void _answer(List<int> places) => setState(() {
    _given.add(places);
    _answered = true;
  });

  Future<void> _next() async {
    unawaited(_listen.stop());
    if (_given.length < _questions!.length) {
      setState(() {
        _answered = false;
        _chosen.clear();
      });
      return;
    }
    final VoiceDrillVerdict verdict;
    try {
      verdict = await widget.drill.verdict(_drill, _seed, _needed, _given);
    } on Object {
      if (mounted) setState(() => _failed = true);
      return;
    }
    if (!mounted) return;
    // A finished set is practice for the weekly goal, passed or not.
    recordLessonPracticeInBackground(
      WeeklyGoalStore(
        accountUserId: AccountScope.maybeOf(context)?.currentUserId,
      ),
      PracticeCourse.forLessonCourse(widget.lesson.course),
    );
    setState(() {
      _verdict = verdict;
      _everPassed |= verdict.passed;
    });
  }

  // Texts -------------------------------------------------------------------

  String _t(UiCopy copy, [Map<String, Object?> values = const {}]) =>
      uiText(context, copy, values: values);

  String _prompt(VoiceDrillQuestion q) => switch (q.kind) {
    'situation' => _t(
      q.shown.length > 2 ? VoiceDrillCopy.breathSpot : VoiceDrillCopy.situation,
    ),
    'higher_note' => _t(VoiceDrillCopy.higherNote),
    'pitch_contour' => _t(DrillCopy.pitchContour),
    'same_different' => _t(DrillCopy.sameDifferent),
    'interval_name' => _t(DrillCopy.intervalUp),
    'major_or_minor' => _t(VoiceDrillCopy.majorOrMinor),
    'relative_home' => _t(
      q.shown[1] == 'major'
          ? VoiceDrillCopy.relativeMinor
          : VoiceDrillCopy.relativeMajor,
      {'v0': drillNoteName(context, q.shown[0])},
    ),
    'interval_number' =>
      q.shown.isEmpty
          ? _t(VoiceDrillCopy.intervalHeard)
          : _t(VoiceDrillCopy.intervalSeen, {
              'v0': q.shown[0],
              'v1': q.shown[1],
            }),
    'degree_syllable' => _t(VoiceDrillCopy.syllable, {'v0': q.shown[0]}),
    'map_phrase_end' => _t(VoiceDrillCopy.mapPhraseEnd, {'v0': q.shown[1]}),
    'map_breath_point' => _t(VoiceDrillCopy.mapBreath, {'v0': q.shown[1]}),
    'map_repeated_phrases' => _t(VoiceDrillCopy.mapRepeated),
    'map_new_phrase' => _t(VoiceDrillCopy.mapNew),
    'map_lowest_phrase' => _t(VoiceDrillCopy.mapLowest),
    'blues_order' => _t(VoiceDrillCopy.bluesOrder),
    'blues_bar' => _t(DrillCopy.bluesBar, {'v0': q.shown[0]}),
    'tap_every_do' => _t(VoiceDrillCopy.tapEveryDo),
    final other => throw StateError('No text for $other'),
  };

  String _option(VoiceDrillQuestion q, int i) {
    final option = q.options[i];
    return switch (q.kind) {
      'pitch_contour' =>
        option
            .split('-')
            .map(
              (m) => _t(switch (m) {
                'up' => DrillCopy.moveUp,
                'down' => DrillCopy.moveDown,
                _ => DrillCopy.moveSame,
              }),
            )
            .join(' · '),
      'relative_home' => drillNoteName(context, option),
      'map_phrase_end' ||
      'map_breath_point' => _t(VoiceDrillCopy.barOption, {'v0': option}),
      'map_new_phrase' ||
      'map_lowest_phrase' => _t(VoiceDrillCopy.phraseOption, {'v0': option}),
      'tap_every_do' => _t(VoiceDrillCopy.noteNumber, {'v0': option}),
      // Chord numbers, syllables and phrase numbers are the same everywhere.
      'blues_order' ||
      'blues_bar' ||
      'degree_syllable' ||
      'map_repeated_phrases' => option,
      _ => _t(VoiceDrillCopy.options[option]!),
    };
  }

  String _answerText(VoiceDrillQuestion q, List<int> places) =>
      places.isEmpty ? '–' : places.map((i) => _option(q, i)).join(' / ');

  bool _same(VoiceDrillQuestion q, List<int> a, List<int> b) {
    List<int> order(List<int> v) =>
        q.reply == VoiceDrillReply.inOrder ? v : ([...v]..sort());
    return order(a).join(',') == order(b).join(',');
  }

  // Sounds ------------------------------------------------------------------

  void _play(List<VoiceDrillTone> tones, String tag) {
    final parts = voiceDrillSound(tones);
    unawaited(
      _listen.playClip(
        (widget.port ?? ReferenceRoutePort.of)(context),
        () async => (
          samples: await Isolate.run(
            () => renderVoiceMix(parts, sampleRate: kReferenceSampleRate),
          ),
          sampleRate: kReferenceSampleRate,
        ),
        tag: tag,
      ),
    );
  }

  Widget _sounds(VoiceDrillQuestion q, List<int> right) => ListenableBuilder(
    listenable: _listen,
    builder: (context, _) {
      final options = q.optionSounds;
      final compare =
          _answered && options.isNotEmpty && !_same(q, _given.last, right);
      Widget button(String tag, UiCopy copy, List<VoiceDrillTone> tones) {
        final playing = _listen.busy && _listen.tag == tag;
        return OutlinedButton.icon(
          key: Key('voice-drill-play-$tag'),
          onPressed: () =>
              playing ? unawaited(_listen.stop()) : _play(tones, tag),
          icon: Icon(playing ? Icons.stop : Icons.volume_up_outlined),
          label: Text(_t(copy)),
        );
      }

      return Padding(
        padding: const EdgeInsets.only(top: OstinatoSpace.mdPlus),
        child: Wrap(
          spacing: OstinatoSpace.sm,
          runSpacing: OstinatoSpace.sm,
          children: [
            if (q.sound.isNotEmpty)
              button(
                'question',
                _answered ? DrillCopy.playAgain : DrillCopy.play,
                q.sound,
              ),
            if (compare) ...[
              button('mine', DrillCopy.playMine, options[_given.last.single]),
              button('expected', DrillCopy.playExpected, options[right.single]),
            ],
            if (_listen.state == ReferenceListenState.unavailable)
              Text(
                _t(ReferenceCopy.unavailable),
                key: const Key('voice-drill-audio-unavailable'),
              ),
          ],
        ),
      );
    },
  );

  // Page --------------------------------------------------------------------

  void _leave() => Navigator.of(context).pop(_everPassed);

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: Scaffold(
      backgroundColor: OstinatoPalette.of(context).surface,
      appBar: AppBar(
        title: Text(widget.lesson.title.of(context)),
        leading: BackButton(onPressed: _leave),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            OstinatoSpace.lg,
            OstinatoSpace.sm,
            OstinatoSpace.lg,
            OstinatoSpace.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _failed
                ? [
                    Text(
                      _t(VoiceDrillCopy.unavailable),
                      key: const Key('voice-drill-unavailable'),
                      style: _body,
                    ),
                  ]
                : _questions == null
                ? const []
                : _verdict != null
                ? _result(_verdict!)
                : _question(_questions![_index]),
          ),
        ),
      ),
    ),
  );

  int get _index => _answered ? _given.length - 1 : _given.length;

  TextStyle get _body => hankenText(size: OstinatoType.body, height: 1.4);

  List<Widget> _question(VoiceDrillQuestion q) {
    final palette = OstinatoPalette.of(context);
    final right = _right[_index];
    final situation = q.kind == 'situation'
        ? VoiceDrillCopy.situations[q.shown[1]]
        : null;
    return [
      Text(
        _t(DrillCopy.progress, {'v0': _index + 1, 'v1': _questions!.length}),
        key: const Key('voice-drill-progress'),
        style: monoText(size: OstinatoType.caption, color: palette.textMono),
      ),
      const SizedBox(height: OstinatoSpace.md),
      if (situation != null) ...[
        Text(
          _t(situation),
          key: const Key('voice-drill-situation'),
          style: hankenText(
            size: OstinatoType.title,
            weight: FontWeight.w600,
            height: 1.35,
          ),
        ),
        const SizedBox(height: OstinatoSpace.sm),
      ],
      Text(
        _prompt(q),
        key: const Key('voice-drill-prompt'),
        style: situation != null
            ? _body
            : hankenText(
                size: OstinatoType.title,
                weight: FontWeight.w600,
                height: 1.35,
              ),
      ),
      if (q.kind == 'situation' && q.shown.length > 2)
        Padding(
          padding: const EdgeInsets.only(top: OstinatoSpace.md),
          child: Text(
            voiceSpotLine(q.shown[2]),
            key: const Key('voice-drill-line'),
            textDirection: TextDirection.ltr,
            style: monoText(
              size: OstinatoType.bodyPlus,
              color: palette.textBody,
            ),
          ),
        ),
      if (q.sound.isNotEmpty || q.optionSounds.isNotEmpty) _sounds(q, right),
      if (q.kind == 'tap_every_do')
        Padding(
          padding: const EdgeInsets.only(top: OstinatoSpace.mdPlus),
          child: Semantics(
            // The staff in words: the letters alone, not which one is do.
            label: _t(DrillCopy.trebleClef),
            value: [
              for (final n in q.shown)
                drillNoteName(context, n.replaceAll(RegExp(r'\d'), '')),
            ].join(', '),
            child: AspectRatio(
              aspectRatio: 2.4,
              child: CustomPaint(
                key: const Key('voice-drill-staff'),
                painter: DrillStaffPainter(
                  staff: DrillStaff(clef: 'treble', notes: q.shown),
                  palette: palette,
                ),
              ),
            ),
          ),
        ),
      const SizedBox(height: OstinatoSpace.lg),
      for (var i = 0; i < q.options.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: OstinatoSpace.sm),
          child: _choice(q, i, right),
        ),
      if (!_answered && q.reply != VoiceDrillReply.one) ...[
        if (_chosen.isNotEmpty)
          TextButton(
            key: const Key('voice-drill-clear'),
            onPressed: () => setState(_chosen.clear),
            child: Text(_t(DrillCopy.clear)),
          ),
        FilledButton(
          key: const Key('voice-drill-check'),
          onPressed:
              _chosen.isEmpty ||
                  (q.reply == VoiceDrillReply.inOrder &&
                      _chosen.length < q.options.length)
              ? null
              : () => _answer([..._chosen]),
          child: Text(_t(DrillCopy.check)),
        ),
      ],
      if (_answered) ...[
        const SizedBox(height: OstinatoSpace.xs),
        Semantics(
          liveRegion: true,
          child: Text(
            _same(q, _given.last, right)
                ? _t(DrillCopy.matches)
                : _t(DrillCopy.differs, {
                    'v0': _answerText(q, _given.last),
                    'v1': _answerText(q, right),
                  }),
            key: const Key('voice-drill-feedback'),
            style: _body,
          ),
        ),
        const SizedBox(height: OstinatoSpace.md),
        FilledButton(
          key: const Key('voice-drill-next'),
          onPressed: () => unawaited(_next()),
          child: Text(
            _t(
              _given.length == _questions!.length
                  ? DrillCopy.seeResult
                  : DrillCopy.next,
            ),
          ),
        ),
      ],
    ];
  }

  Widget _choice(VoiceDrillQuestion q, int i, List<int> right) {
    final palette = OstinatoPalette.of(context);
    final mine = _answered ? _given.last : _chosen;
    final chosen = mine.contains(i);
    final expected = _answered && right.contains(i);
    final inOrder = q.reply == VoiceDrillReply.inOrder;
    final Color? border = expected
        ? palette.success
        : chosen
        ? (_answered ? palette.warnInk : palette.ink)
        : null;
    return Semantics(
      selected: chosen,
      child: OutlinedButton(
        key: Key('voice-drill-option-$i'),
        style: OutlinedButton.styleFrom(
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsets.all(OstinatoSpace.mdPlus),
          side: border == null ? null : BorderSide(color: border, width: 2),
          disabledForegroundColor: palette.textBody,
        ),
        onPressed: _answered
            ? null
            : () {
                if (q.reply == VoiceDrillReply.one) {
                  _answer([i]);
                } else {
                  setState(() {
                    if (!_chosen.remove(i)) _chosen.add(i);
                  });
                }
              },
        child: Row(
          children: [
            Expanded(
              child: Text(
                _option(q, i),
                style: hankenText(
                  size: OstinatoType.bodyPlus,
                  color: palette.textBody,
                ),
              ),
            ),
            if (inOrder)
              Text(
                [
                  if (chosen) '${mine.indexOf(i) + 1}',
                  if (_answered) '(${right.indexOf(i) + 1})',
                ].join(' '),
                style: monoText(
                  size: OstinatoType.body,
                  color: palette.textMono,
                ),
              )
            else if (expected)
              Icon(Icons.check_circle, color: palette.success, size: 18)
            else if (_answered && chosen)
              Icon(Icons.change_history, color: palette.warnInk, size: 18)
            else if (q.reply == VoiceDrillReply.every)
              Icon(
                chosen ? Icons.check_box : Icons.check_box_outline_blank,
                color: palette.textMuted,
                size: 18,
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _result(VoiceDrillVerdict verdict) {
    final again = [for (final i in verdict.askAgain) _questions![i.toInt()]];
    return [
      Text(
        _t(DrillCopy.resultTitle),
        style: hankenText(
          size: OstinatoType.titlePlus,
          weight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: OstinatoSpace.smPlus),
      Text(
        _t(VoiceDrillCopy.score, {
          'v0': verdict.correct,
          'v1': _questions!.length,
          'v2': _needed,
        }),
        key: const Key('voice-drill-score'),
        style: _body,
      ),
      const SizedBox(height: OstinatoSpace.sm),
      Text(
        _t(verdict.passed ? VoiceDrillCopy.passed : DrillCopy.notYet),
        key: const Key('voice-drill-verdict'),
        style: _body,
      ),
      if (again.isNotEmpty) ...[
        const SizedBox(height: OstinatoSpace.md),
        Text(
          _t(VoiceDrillCopy.lessCareful),
          key: const Key('voice-drill-less-careful'),
          style: _body,
        ),
        for (final q in again)
          Padding(
            padding: const EdgeInsets.only(top: OstinatoSpace.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _t(VoiceDrillCopy.situations[q.shown[1]]!),
                  style: hankenText(
                    size: OstinatoType.body,
                    weight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
                Text(
                  _answerText(q, _right[_questions!.indexOf(q)]),
                  style: _body,
                ),
              ],
            ),
          ),
      ],
      const SizedBox(height: OstinatoSpace.lg),
      if (!verdict.passed) ...[
        FilledButton(
          key: const Key('voice-drill-new-set'),
          onPressed: _newSet,
          child: Text(_t(DrillCopy.newSet)),
        ),
        const SizedBox(height: OstinatoSpace.sm),
      ],
      OutlinedButton(
        key: const Key('voice-drill-back'),
        onPressed: _leave,
        child: Text(_t(DrillCopy.backToLesson)),
      ),
    ];
  }
}
