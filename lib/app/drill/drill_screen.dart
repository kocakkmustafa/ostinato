import 'dart:async';
import 'dart:isolate';

import 'package:flutter/material.dart';

import '../account_connection.dart';
import '../app_locale.dart';
import '../app_theme.dart';
import '../course/ear_weak_points.dart';
import '../course/ear_weak_points_store.dart';
import '../curriculum/v1_lesson.dart';
import '../design/busy.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../ui_copy.dart';
import 'drill_copy.dart';
import 'drill_dictation.dart';
import 'drill_figures.dart';
import 'drill_hand.dart';
import 'drill_keyboard.dart';
import 'drill_order.dart';
import 'drill_piano_copy.dart';
import 'drill_theory.dart';
import 'drill_generator.dart';
import '../practice/loop/reference_copy.dart';
import '../practice/loop/reference_listen.dart';
import '../practice/loop/v1_course_copy.dart';
import '../retention/weekly_goal.dart';
import '../retention/weekly_goal_store.dart';
import 'drill_session.dart';
import 'drill_sound.dart';
import 'drill_staff.dart';
import 'rust_drills.dart';

/// What a passed drill says about its lesson (O2-096): it never claims more
/// than was saved, and names an unmeasured part only where there is one.
enum DrillPassNote {
  /// The lesson is saved when the learner goes back; it has no other part.
  lesson(DrillCopy.passed, DrillCopy.savedPassed),

  /// The same; its playing part is not measured.
  playing(DrillCopy.passedPlaying, DrillCopy.savedPlaying),

  /// The same; its singing part is the learner's own check.
  singing(DrillCopy.passedSinging, DrillCopy.savedSinging),

  /// Questions beside a measured lesson: nothing is saved for the lesson.
  measuredLesson(DrillCopy.passedMeasured),

  /// One part of a test.
  testPart(DrillCopy.passedPart),

  /// The question half of a camera lesson.
  cameraLesson(DrillCopy.passedCamera);

  const DrillPassNote(this.copy, [this._saved]);

  /// On the result of the drill, before the learner goes back.
  final UiCopy copy;
  final UiCopy? _saved;

  /// On the lesson page, where the pass is saved already.
  UiCopy get saved => _saved ?? copy;
}

/// F2.6 on-screen drill: one question at a time, immediate feedback, a
/// second try for mixed-up questions, a result with the first-try rule (80%, or
/// the lesson's own number).
/// Pops `true` when a session passed.
class DrillScreen extends StatefulWidget {
  const DrillScreen({
    super.key,
    required this.drill,
    required this.title,
    this.seed,
    this.port,
    this.lessonId,
    this.course,
    this.minCorrect,
    this.weakPointsStore,
    this.passNote = DrillPassNote.lesson,
    this.wayBack,
  });

  final V1Drill drill;
  final String title;
  final DrillPassNote passNote;

  /// Shown under a result that did not pass: the lessons to practise first.
  final Widget? wayBack;

  /// OST-080: the lesson this drill belongs to and its course (`ear`/`gtr`).
  /// A finished set of an EAR lesson leaves one first-try result in the
  /// device-only [EarWeakPointsStore]; any other course, or no lesson id,
  /// leaves none. A finished set of any [course] counts as practice.
  final String? lessonId;
  final String? course;

  /// The first tries [drill] needs (`pass.minCorrect`). Null = 80 %, also for
  /// the parts of a level test.
  final int? minCorrect;

  /// Tests pass a store on a temporary directory; the app uses the account's.
  final EarWeakPointsStore? weakPointsStore;

  /// Tests fix the seed; each new set otherwise draws a fresh one.
  final int? seed;

  /// Where heard drills play; defaults to the route's reference output.
  final ReferencePlaybackPort? Function(BuildContext context)? port;

  @override
  State<DrillScreen> createState() => DrillScreenState();
}

class DrillScreenState extends State<DrillScreen> {
  late int _seed = widget.seed ?? DateTime.now().microsecondsSinceEpoch;

  /// Null while the Rust bridge loads, and when it gives no questions.
  DrillSession? _session;
  DrillSession get _s => _session!;
  bool _everPassed = false;

  @visibleForTesting
  DrillSession get session => _s;

  @override
  void initState() {
    super.initState();
    _session = _newSession();
    if (_session != null || RustDrills.shared.down) return;
    unawaited(
      RustDrills.shared.load().then((_) {
        if (mounted) setState(() => _session = _newSession());
      }),
    );
  }

  /// F2.6b: heard questions play through the FK1 reference output.
  final ReferenceListenController _listen = ReferenceListenController();

  @override
  void dispose() {
    _listen.dispose();
    super.dispose();
  }

  void _play(DrillSound sound, String tag) => unawaited(
    _listen.playClip(
      (widget.port ?? ReferenceRoutePort.of)(context),
      () async => (
        samples: await Isolate.run(
          () => renderDrillSound(sound, sampleRate: kReferenceSampleRate),
        ),
        sampleRate: kReferenceSampleRate,
      ),
      tag: tag,
    ),
  );

  Widget _sounds(BuildContext context, DrillQuestion q) => ListenableBuilder(
    listenable: _listen,
    builder: (context, _) {
      final sounds = q.optionSounds;
      final differs = _s.answered && !_s.matchedCurrent;
      final entry = q.entry, written = _s.written;
      final DrillSound? mine = !differs
          ? null
          : entry != null && written != null
          ? entry.kind == DrillEntryKind.rhythm
                ? rhythmSound(written, bpm: entry.bpm)
                : melodyAnswerSound(entry, written)
          : sounds?[_s.chosen!];
      final DrillSound? expected = entry != null ? q.sound : sounds?[q.answer];
      Widget button(String tag, UiCopy copy, DrillSound sound) =>
          OutlinedButton.icon(
            key: Key('drill-play-$tag'),
            onPressed: () => _listen.busy && _listen.tag == tag
                ? unawaited(_listen.stop())
                : _play(sound, tag),
            icon: Icon(
              _listen.busy && _listen.tag == tag
                  ? Icons.stop
                  : Icons.volume_up_outlined,
            ),
            label: Text(uiText(context, copy)),
          );
      return Wrap(
        spacing: OstinatoSpace.sm,
        runSpacing: OstinatoSpace.sm,
        children: [
          button(
            'question',
            _s.answered ? DrillCopy.playAgain : DrillCopy.play,
            q.sound!,
          ),
          if (mine != null) button('mine', DrillCopy.playMine, mine),
          if (mine != null && expected != null)
            button('expected', DrillCopy.playExpected, expected),
          if (_listen.state == ReferenceListenState.unavailable)
            Text(
              uiText(context, ReferenceCopy.unavailable),
              key: const Key('drill-audio-unavailable'),
            ),
        ],
      );
    },
  );

  DrillSession? _newSession() {
    final questions = isRustDrill(widget.drill)
        ? RustDrills.shared.questions(widget.drill, seed: _seed)
        : generateDrill(widget.drill, seed: _seed);
    return questions == null
        ? null
        : DrillSession(questions, minCorrect: widget.minCorrect);
  }

  void _newSet() => setState(() {
    unawaited(_listen.stop());
    _seed++;
    _session = _newSession();
    _recorded = false;
  });

  /// One record per finished set, taken when the result is reached (never from
  /// `build`, which runs on every redraw): for the weekly goal and, on an ear
  /// lesson, for OST-080's repetition list.
  bool _recorded = false;

  Future<void> _next() async {
    unawaited(_listen.stop());
    setState(_s.next);
    if (_s.finished) await _recordResult();
  }

  Future<void> _recordResult() async {
    final (lessonId, course) = (widget.lessonId, widget.course);
    if (_recorded || course == null) return;
    _recorded = true;
    final accountId = AccountScope.maybeOf(context)?.currentUserId;
    // O2-144: a finished set is practice for the weekly goal, passed or not.
    recordLessonPracticeInBackground(
      WeeklyGoalStore(accountUserId: accountId),
      PracticeCourse.forLessonCourse(course),
    );
    if (course != earCourseId || lessonId == null) return;
    final store =
        widget.weakPointsStore ?? EarWeakPointsStore(accountUserId: accountId);
    // `record` never throws; a failed write is simply no record.
    await store.record(
      course: earCourseId,
      lessonId: lessonId,
      firstTries: _s.firstTries,
      matched: _s.matched,
      passed: _s.passed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_everPassed);
      },
      child: Scaffold(
        backgroundColor: palette.surface,
        appBar: AppBar(
          title: Text(widget.title),
          leading: BackButton(
            onPressed: () => Navigator.of(context).pop(_everPassed),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              OstinatoSpace.lg,
              OstinatoSpace.sm,
              OstinatoSpace.lg,
              OstinatoSpace.xl,
            ),
            child: switch (_session) {
              null => _noQuestions(context),
              final s when s.finished => _result(context),
              _ => _question(context),
            },
          ),
        ),
      ),
    );
  }

  /// O2-143: the Rust bridge is loading, or it has no questions for us.
  Widget _noQuestions(BuildContext context) =>
      RustDrills.shared.closes(widget.drill)
      ? Text(
          uiText(context, V1CourseCopy.bannerDrill),
          key: const Key('drill-unavailable'),
          style: hankenText(size: OstinatoType.body, height: 1.4),
        )
      : const Center(child: OstinatoBusy());

  Widget _question(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final q = _s.current;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // One ordering task is not "question 1 of 1".
        if (_s.isReview || _s.questionCount > 1) ...[
          Text(
            _s.isReview
                ? uiText(context, DrillCopy.review)
                : uiText(
                    context,
                    DrillCopy.progress,
                    values: {'v0': _s.number, 'v1': _s.questionCount},
                  ),
            key: const Key('drill-progress'),
            style: monoText(
              size: OstinatoType.caption,
              color: palette.textMono,
            ),
          ),
          const SizedBox(height: OstinatoSpace.md),
        ],
        if (q.hand case final hand?)
          Text(
            uiText(
              context,
              hand == 'right' ? DrillCopy.handRight : DrillCopy.handLeft,
            ),
            key: const Key('drill-which-hand'),
            style: hankenText(
              size: OstinatoType.title,
              weight: FontWeight.w600,
              height: 1.35,
            ),
          ),
        Text(
          uiText(context, _promptCopy(q.kind), values: _values(context, q)),
          key: const Key('drill-prompt'),
          style: hankenText(
            size: OstinatoType.title,
            weight: FontWeight.w600,
            height: 1.35,
          ),
        ),
        if (q.sound != null) ...[
          const SizedBox(height: OstinatoSpace.mdPlus),
          _sounds(context, q),
        ],
        if (q.staff case final staff?) ...[
          const SizedBox(height: OstinatoSpace.mdPlus),
          Semantics(
            label: uiText(context, switch (staff) {
              DrillStaff(:final sign?) => staffSignSeen(sign),
              DrillStaff(clef: 'treble') => DrillCopy.trebleClef,
              _ => DrillCopy.bassClef,
            }),
            child: AspectRatio(
              aspectRatio: 2.4,
              child: CustomPaint(
                key: const Key('drill-staff'),
                painter: DrillStaffPainter(staff: staff, palette: palette),
              ),
            ),
          ),
        ],
        for (var i = 0; i < q.staves.length; i++) ...[
          const SizedBox(height: OstinatoSpace.md),
          Text(
            uiText(context, DrillCopy.staffLabel, values: {'v0': q.options[i]}),
            style: monoText(
              size: OstinatoType.caption,
              color: palette.textMono,
            ),
          ),
          AspectRatio(
            aspectRatio: 2.8,
            child: CustomPaint(
              key: Key('drill-staff-${q.options[i]}'),
              painter: DrillStaffPainter(staff: q.staves[i], palette: palette),
            ),
          ),
        ],
        if (q.finger case final finger?) ...[
          const SizedBox(height: OstinatoSpace.mdPlus),
          Center(
            child: SizedBox(
              width: OstinatoSize.figureWidth,
              height: OstinatoSize.figureHeight,
              child: Semantics(
                label: q.hand == null
                    ? null
                    : uiText(context, pianoFingerCopy(finger)),
                child: CustomPaint(
                  key: const Key('drill-hand'),
                  painter: DrillHandPainter(
                    // A guitarist counts from the index finger, a pianist
                    // from the thumb.
                    marked: q.hand == null ? finger : finger - 1,
                    mirrored: q.hand == 'right',
                    palette: palette,
                  ),
                ),
              ),
            ),
          ),
        ],
        if (q.keys.isNotEmpty) ...[
          const SizedBox(height: OstinatoSpace.mdPlus),
          AspectRatio(
            aspectRatio: 3.4,
            child: CustomPaint(
              key: const Key('drill-keyboard'),
              painter: DrillKeyboardPainter(marked: q.keys, palette: palette),
            ),
          ),
        ],
        if (q.fretWindow case final window?) ...[
          const SizedBox(height: OstinatoSpace.mdPlus),
          AspectRatio(
            aspectRatio: 2.6,
            child: CustomPaint(
              key: const Key('drill-fretboard'),
              painter: FretboardPainter(
                window: window,
                marks: q.marks,
                palette: palette,
                // CustomPaint yazısı `Text` gibi boldText'e kendiliğinden uymaz.
                labelStyle: monoText(
                  size: OstinatoType.caption,
                  weight: MediaQuery.boldTextOf(context)
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: palette.textMuted,
                ),
              ),
            ),
          ),
        ],
        switch (q.figure) {
          ChordShapeFigure(:final frets) => Padding(
            padding: const EdgeInsets.only(top: OstinatoSpace.mdPlus),
            child: ChordDiagram(frets: frets),
          ),
          ChordChartFigure(:final sign) => Padding(
            padding: const EdgeInsets.only(top: OstinatoSpace.mdPlus),
            child: ChordChart(sign: sign),
          ),
          final KeyboardFigure keyboard => Padding(
            padding: const EdgeInsets.only(top: OstinatoSpace.mdPlus),
            child: DrillKeyboard(
              figure: keyboard,
              expected: q.answer,
              chosen: _s.chosen,
              onChoose: (i) => setState(() => _s.choose(i)),
            ),
          ),
          // The guitar's points are the answers, below.
          GuitarPartsFigure() || null => const SizedBox.shrink(),
        },
        const SizedBox(height: OstinatoSpace.lg),
        if (q.order.isNotEmpty)
          OrderInput(
            key: ValueKey('${identityHashCode(q)} ${_s.isReview}'),
            steps: q.options,
            enabled: !_s.answered,
            onSubmit: (entered) => setState(() => _s.submitOrder(entered)),
          )
        else if (q.figure is GuitarPartsFigure)
          GuitarPartsAnswer(
            parts: q.options,
            expected: q.answer,
            chosen: _s.chosen,
            onChoose: (i) => setState(() => _s.choose(i)),
          )
        else if (q.entry case final entry?)
          DictationInput(
            key: ValueKey(identityHashCode(q)),
            entry: entry,
            enabled: !_s.answered,
            onSubmit: (entered) => setState(() => _s.submit(entered)),
          )
        else
          for (var i = 0; i < q.options.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: OstinatoSpace.sm),
              child: _option(context, q, i),
            ),
        if (_s.answered) ...[
          const SizedBox(height: OstinatoSpace.xs),
          Text(
            _s.matchedCurrent
                ? uiText(context, DrillCopy.matches)
                : q.order.isNotEmpty
                ? uiText(
                    context,
                    DrillCopy.orderPlaced,
                    values: {'v0': _s.placed(_s.written!), 'v1': q.points},
                  )
                : uiText(
                    context,
                    DrillCopy.differs,
                    values: {
                      'v0': q.entry != null
                          ? writtenLabel(context, q.entry!, _s.written!)
                          : _label(context, q, q.options[_s.chosen!]),
                      'v1': q.entry != null
                          ? writtenLabel(context, q.entry!, q.entry!.answer)
                          : _label(context, q, q.expected),
                    },
                  ),
            key: const Key('drill-feedback'),
            style: hankenText(size: OstinatoType.body, height: 1.4),
          ),
          if (!_s.matchedCurrent)
            for (final (i, step) in q.order.indexed)
              Padding(
                key: Key('drill-order-$i'),
                padding: const EdgeInsets.only(top: OstinatoSpace.sm),
                child: OrderedStep(number: i + 1, step: step),
              ),
          const SizedBox(height: OstinatoSpace.md),
          FilledButton(
            key: const Key('drill-next'),
            onPressed: _next,
            child: Text(
              uiText(context, _s.onLast ? DrillCopy.seeResult : DrillCopy.next),
            ),
          ),
        ],
      ],
    );
  }

  Widget _option(BuildContext context, DrillQuestion q, int i) {
    final palette = OstinatoPalette.of(context);
    final answered = _s.answered;
    final isExpected = i == q.answer;
    final isChosen = i == _s.chosen;
    final Color? border = !answered
        ? null
        : isExpected
        ? palette.success
        : isChosen
        ? palette.warnInk
        : null;
    return OutlinedButton(
      key: Key('drill-option-$i'),
      style: OutlinedButton.styleFrom(
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsets.symmetric(
          horizontal: OstinatoSpace.mdPlus,
          vertical: OstinatoSpace.mdPlus,
        ),
        side: border == null ? null : BorderSide(color: border, width: 2),
        // Answered options stay readable: the result is shown on them.
        disabledForegroundColor: palette.textBody,
      ),
      onPressed: answered ? null : () => setState(() => _s.choose(i)),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _optionText(context, q, i),
              semanticsLabel: _optionSaid(context, q, i),
              style: hankenText(
                size: OstinatoType.bodyPlus,
                color: answered && !isExpected && !isChosen
                    ? palette.textMuted
                    : palette.textBody,
              ),
            ),
          ),
          if (answered && isExpected)
            Icon(Icons.check_circle, color: palette.success, size: 18)
          else if (answered && isChosen)
            Icon(Icons.change_history, color: palette.warnInk, size: 18),
        ],
      ),
    );
  }

  /// A numbered key is called by its number until it is answered.
  String _optionText(BuildContext context, DrillQuestion q, int i) {
    final label = _label(context, q, q.options[i]);
    if (q.kind != DrillPromptKind.keyTap) return label;
    final key = uiText(context, DrillCopy.keyN, values: {'v0': i + 1});
    return _s.answered ? '$key · $label' : key;
  }

  /// The same for a screen reader, with the place of the key.
  String? _optionSaid(BuildContext context, DrillQuestion q, int i) =>
      switch (q.figure) {
        KeyboardFigure(:final choices) when choices.isNotEmpty =>
          '${_optionText(context, q, i)}. '
              '${keyPlace(context, choices[i])}',
        _ => null,
      };

  Widget _result(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final passed = _s.passed;
    if (passed) _everPassed = true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          uiText(context, DrillCopy.resultTitle),
          style: hankenText(
            size: OstinatoType.titlePlus,
            weight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: OstinatoSpace.smPlus),
        Text(
          uiText(
            context,
            _s.total > _s.questionCount
                ? DrillCopy.orderScore
                : DrillCopy.resultScore,
            values: {'v0': _s.matched, 'v1': _s.total, 'v2': _s.needed},
          ),
          key: const Key('drill-score'),
          style: hankenText(size: OstinatoType.bodyPlus, height: 1.4),
        ),
        const SizedBox(height: OstinatoSpace.sm),
        Text(
          uiText(context, passed ? widget.passNote.copy : DrillCopy.notYet),
          key: const Key('drill-verdict'),
          style: hankenText(
            size: OstinatoType.body,
            height: 1.4,
            color: passed ? palette.success : palette.textBody,
          ),
        ),
        const SizedBox(height: OstinatoSpace.lg),
        if (!passed)
          FilledButton(
            key: const Key('drill-new-set'),
            onPressed: _newSet,
            child: Text(uiText(context, DrillCopy.newSet)),
          ),
        if (!passed && !_everPassed) ?widget.wayBack,
        const SizedBox(height: OstinatoSpace.sm),
        OutlinedButton(
          key: const Key('drill-back'),
          onPressed: () => Navigator.of(context).pop(_everPassed),
          child: Text(uiText(context, DrillCopy.backToLesson)),
        ),
      ],
    );
  }

  UiCopy _promptCopy(DrillPromptKind k) => switch (k) {
    DrillPromptKind.noteAtFret => DrillCopy.noteAtFret,
    DrillPromptKind.fretOfNote => DrillCopy.fretOfNote,
    DrillPromptKind.enharmonic => DrillCopy.enharmonic,
    DrillPromptKind.scaleStep => DrillCopy.scaleStep,
    DrillPromptKind.pentatonicNote => DrillCopy.pentatonicNote,
    DrillPromptKind.chordTones => DrillCopy.chordTones,
    DrillPromptKind.romanNumeral => DrillCopy.romanNumeral,
    DrillPromptKind.bluesLine => DrillCopy.bluesLine,
    DrillPromptKind.bluesBar => DrillCopy.bluesBar,
    DrillPromptKind.tempoCompare => DrillCopy.tempoCompare,
    DrillPromptKind.pitchDirection => DrillCopy.pitchDirection,
    DrillPromptKind.pitchContour => DrillCopy.pitchContour,
    DrillPromptKind.sameDifferent => DrillCopy.sameDifferent,
    DrillPromptKind.intervalName =>
      _s.current.values['v0'] == 'descending'
          ? DrillCopy.intervalDown
          : DrillCopy.intervalUp,
    DrillPromptKind.chordQuality => DrillCopy.chordQuality,
    DrillPromptKind.staffNote => DrillCopy.staffNote,
    DrillPromptKind.keySignature => DrillCopy.keySignature,
    DrillPromptKind.staffInterval => DrillCopy.staffInterval,
    DrillPromptKind.tonicOrNot => DrillCopy.tonicOrNot,
    DrillPromptKind.rhythmDictation => DrillCopy.rhythmDictation,
    DrillPromptKind.stepSize => DrillCopy.stepSize,
    DrillPromptKind.staffPlace => DrillCopy.staffPlace,
    DrillPromptKind.staffSymbol => DrillCopy.staffSymbol,
    DrillPromptKind.beatsInBar => DrillCopy.beatsInBar,
    DrillPromptKind.halfStepPlace => DrillCopy.halfStepPlace,
    DrillPromptKind.degreeOverDrone => DrillCopy.degreeOverDrone,
    DrillPromptKind.staffMatch => DrillCopy.staffMatch,
    DrillPromptKind.fingerNumber => DrillCopy.fingerNumber,
    DrillPromptKind.tempoWord => switch (_s.current.values['v0']) {
      'very_slow' => DrillCopy.tempoVerySlow,
      'slow' => DrillCopy.tempoSlow,
      'walking_pace' => DrillCopy.tempoWalking,
      'medium' => DrillCopy.tempoMedium,
      'fast' => DrillCopy.tempoFast,
      'slowest_of_the_five' => DrillCopy.tempoSlowest,
      _ => DrillCopy.tempoFastest,
    },
    DrillPromptKind.strumPattern => DrillCopy.strumPattern,
    DrillPromptKind.chordSuffix => DrillCopy.chordSuffix,
    DrillPromptKind.pegTurn => switch (_s.current.values['v0']) {
      'wind_string_onto_post' => DrillCopy.pegWind,
      'unwind_string_from_post' => DrillCopy.pegUnwind,
      'pitch_too_low' => DrillCopy.pegTooLow,
      'pitch_too_high' => DrillCopy.pegTooHigh,
      'string_goes_slack' => DrillCopy.pegSlack,
      _ => DrillCopy.pegTight,
    },
    DrillPromptKind.tabOrNote => switch (_s.current.values['v0']) {
      'three_on_the_lowest_line' => DrillCopy.tabThree,
      'e_in_the_staff' => DrillCopy.tabE,
      'zero_on_a_string_line' => DrillCopy.tabZero,
      'g_named_in_a_song_sheet' => DrillCopy.tabG,
      _ => DrillCopy.tabTwo,
    },
    DrillPromptKind.melodicDictation =>
      (_s.current.entry?.given.isNotEmpty ?? false)
          ? DrillCopy.melodicDictationGiven
          : DrillCopy.melodicDictation,
    DrillPromptKind.chordDiagram => DrillCopy.chordDiagram,
    DrillPromptKind.triadRoman => DrillCopy.triadRoman,
    DrillPromptKind.guitarPart => DrillCopy.guitarPart,
    DrillPromptKind.stringNote => DrillCopy.stringNote,
    DrillPromptKind.careOrder => DrillCopy.careOrder,
    DrillPromptKind.openString => DrillCopy.openString,
    DrillPromptKind.openStringAfter => DrillCopy.openStringAfter,
    DrillPromptKind.chartSign => DrillCopy.staffSymbol,
    DrillPromptKind.keyTap ||
    DrillPromptKind.keyName ||
    DrillPromptKind.scaleFinger ||
    DrillPromptKind.scaleKey ||
    DrillPromptKind.handFinger ||
    DrillPromptKind.symbolOfNotes ||
    DrillPromptKind.staffSign ||
    DrillPromptKind.pedalFact ||
    DrillPromptKind.pedalChoice => pianoPromptCopy(_s.current),
  };

  /// Note names in values get the local name in Turkish (`C# (Do#)`).
  Map<String, Object> _values(BuildContext context, DrillQuestion q) => {
    for (final e in q.values.entries)
      e.key: switch ((q.kind, e.key)) {
        (DrillPromptKind.fretOfNote, 'v0') ||
        (DrillPromptKind.enharmonic, 'v0') ||
        (DrillPromptKind.scaleStep, 'v0') ||
        (DrillPromptKind.pentatonicNote, 'v0') ||
        (DrillPromptKind.tonicOrNot, 'v0') ||
        (DrillPromptKind.melodicDictation, 'v1') ||
        (DrillPromptKind.stepSize, 'v0') ||
        (DrillPromptKind.halfStepPlace, 'v0') ||
        (DrillPromptKind.degreeOverDrone, 'v0') ||
        (DrillPromptKind.triadRoman, 'v0') ||
        (
          DrillPromptKind.romanNumeral,
          'v0',
        ) => drillNoteName(context, e.value as String),
        (DrillPromptKind.keyTap, 'v0') => drillNoteName(
          context,
          e.value as String,
        ),
        (DrillPromptKind.scaleFinger || DrillPromptKind.scaleKey, 'v0') =>
          pianoScaleName(context, e.value as String),
        (DrillPromptKind.symbolOfNotes, 'v0') => _notes(
          context,
          e.value as String,
        ),
        (DrillPromptKind.pedalFact, 'v0') =>
          e.value == 'ped_mark' ? 'Ped.' : '*',
        (DrillPromptKind.pedalChoice, 'v0') => uiText(
          context,
          pedalPassageCopy(e.value as String),
        ),
        (DrillPromptKind.guitarPart, 'v0') => uiText(
          context,
          guitarPartCopy(e.value as String),
        ),
        _ => e.value,
      },
  };

  String _label(
    BuildContext context,
    DrillQuestion q,
    String option,
  ) => switch (q.kind) {
    DrillPromptKind.fretOfNote => uiText(
      context,
      DrillCopy.fretOption,
      values: {'v0': option},
    ),
    DrillPromptKind.scaleStep => uiText(
      context,
      DrillCopy.stepOption,
      values: {'v0': option},
    ),
    DrillPromptKind.noteAtFret ||
    DrillPromptKind.enharmonic ||
    DrillPromptKind.pentatonicNote ||
    DrillPromptKind.keyTap ||
    DrillPromptKind.keyName ||
    DrillPromptKind.scaleKey => drillNoteName(context, option),
    DrillPromptKind.staffSign ||
    DrillPromptKind.pedalFact ||
    DrillPromptKind.pedalChoice => uiText(context, pianoAnswerCopy(option)),
    DrillPromptKind.scaleFinger || DrillPromptKind.handFinger => option,
    DrillPromptKind.chordTones => _notes(context, option),
    // Chord symbols (A7, Dmaj7) stay international.
    DrillPromptKind.symbolOfNotes ||
    DrillPromptKind.romanNumeral ||
    DrillPromptKind.bluesLine ||
    DrillPromptKind.bluesBar => option,
    DrillPromptKind.tempoCompare ||
    DrillPromptKind.pitchDirection ||
    DrillPromptKind.sameDifferent ||
    DrillPromptKind.intervalName ||
    DrillPromptKind.chordQuality ||
    DrillPromptKind.triadRoman => uiText(context, _heardWord(option)),
    DrillPromptKind.chordDiagram => option,
    DrillPromptKind.guitarPart => uiText(context, guitarPartCopy(option)),
    DrillPromptKind.stringNote => musicPitch(context, option),
    DrillPromptKind.careOrder => uiText(context, careStepCopy(option)),
    DrillPromptKind.chartSign => uiText(context, switch (option) {
      'repeat_start' => DrillCopy.repeatStart,
      'repeat_end' => DrillCopy.repeatEnd,
      'first_ending' => DrillCopy.firstEnding,
      'second_ending' => DrillCopy.secondEnding,
      _ => DrillCopy.doubleBarLine,
    }),
    DrillPromptKind.staffNote => drillNoteName(context, option),
    DrillPromptKind.keySignature => uiText(
      context,
      DrillCopy.keyOption,
      values: {'v0': drillNoteName(context, option)},
    ),
    DrillPromptKind.staffInterval => uiText(context, switch (option) {
      '2' => DrillCopy.number2,
      '3' => DrillCopy.number3,
      '4' => DrillCopy.number4,
      '5' => DrillCopy.number5,
      '6' => DrillCopy.number6,
      '7' => DrillCopy.number7,
      _ => DrillCopy.number8,
    }),
    DrillPromptKind.rhythmDictation ||
    DrillPromptKind.melodicDictation => option,
    DrillPromptKind.stepSize => uiText(
      context,
      option == 'whole' ? DrillCopy.wholeStep : DrillCopy.halfStep,
    ),
    DrillPromptKind.staffPlace => uiText(
      context,
      option.startsWith('line') ? DrillCopy.lineN : DrillCopy.spaceN,
      values: {'v0': option.split('_').last},
    ),
    DrillPromptKind.staffSymbol => uiText(context, switch (option) {
      'bar_line' => DrillCopy.barLine,
      'double_bar_line' => DrillCopy.doubleBarLine,
      _ => DrillCopy.timeSignature44,
    }),
    DrillPromptKind.halfStepPlace =>
      option == 'none'
          ? uiText(context, DrillCopy.noHalfStep)
          : uiText(
              context,
              DrillCopy.betweenNotes,
              values: {
                'v0': option.split('-').first,
                'v1': option.split('-').last,
              },
            ),
    DrillPromptKind.degreeOverDrone => uiText(
      context,
      DrillCopy.stepOption,
      values: {'v0': option},
    ),
    DrillPromptKind.staffMatch => uiText(
      context,
      DrillCopy.staffLabel,
      values: {'v0': option},
    ),
    DrillPromptKind.fingerNumber => option,
    DrillPromptKind.openString ||
    DrillPromptKind.openStringAfter => _stringLabel(context, option),
    // Italian tempo words and the strum name D DU UDU stay as written.
    DrillPromptKind.tempoWord => option[0].toUpperCase() + option.substring(1),
    DrillPromptKind.strumPattern => switch (option) {
      'all_down' => uiText(context, DrillCopy.strumAllDown),
      'down_up_eighths' => uiText(context, DrillCopy.strumDownUpEighths),
      _ => 'D DU UDU',
    },
    DrillPromptKind.chordSuffix => uiText(context, switch (option) {
      'suspended' => DrillCopy.suffixSus,
      'dominant_seventh' => DrillCopy.suffixSeventh,
      _ => DrillCopy.suffixAdd9,
    }),
    DrillPromptKind.pegTurn => uiText(
      context,
      option == 'string_tighter_pitch_up'
          ? DrillCopy.pegTighter
          : DrillCopy.pegLooser,
    ),
    DrillPromptKind.tabOrNote => uiText(
      context,
      option == 'tab_number' ? DrillCopy.tabNumber : DrillCopy.noteName,
    ),
    DrillPromptKind.beatsInBar => uiText(
      context,
      DrillCopy.beatsOption,
      values: {'v0': option},
    ),
    DrillPromptKind.tonicOrNot => uiText(
      context,
      option == 'tonic' ? DrillCopy.tonicYes : DrillCopy.tonicNo,
    ),
    DrillPromptKind.pitchContour =>
      option.split('-').map((w) => uiText(context, _heardWord(w))).join(' → '),
  };

  /// `C E G` as "C · E · G", each with its local name.
  String _notes(BuildContext context, String notes) =>
      notes.split(' ').map((n) => drillNoteName(context, n)).join(' · ');

  /// "String 6 · E".
  String _stringLabel(BuildContext context, String string) {
    final note = sharpName(fretMidi(int.parse(string), 0)).name;
    return uiText(
      context,
      DrillCopy.openStringOption,
      values: {'v0': string, 'v1': drillNoteName(context, note)},
    );
  }

  static UiCopy _heardWord(String key) => switch (key) {
    'faster' => DrillCopy.faster,
    'slower' => DrillCopy.slower,
    'same' => DrillCopy.same,
    'higher' => DrillCopy.higher,
    'lower' => DrillCopy.lower,
    'different' => DrillCopy.different,
    'up' => DrillCopy.moveUp,
    'down' => DrillCopy.moveDown,
    'm2' => DrillCopy.minor2,
    'M2' => DrillCopy.major2,
    'm3' => DrillCopy.minor3,
    'M3' => DrillCopy.major3,
    'P4' => DrillCopy.perfect4,
    'TT' => DrillCopy.tritone,
    'P5' => DrillCopy.perfect5,
    'm6' => DrillCopy.minor6,
    'M6' => DrillCopy.major6,
    'm7' => DrillCopy.minor7,
    'M7' => DrillCopy.major7,
    'P8' => DrillCopy.octave,
    'major' => DrillCopy.qualityMajor,
    'minor' => DrillCopy.qualityMinor,
    'dominant7' => DrillCopy.qualityDominant7,
    'diminished' => DrillCopy.qualityDiminished,
    _ => throw ArgumentError.value(key, 'key'),
  };
}

/// A note letter with accidental and no octave, localized like
/// [musicPitch]: `C#` stays `C#` in English and reads `C# (Do#)` in Turkish.
String drillNoteName(BuildContext context, String note) {
  final m = RegExp(r'^([A-G])(#{0,2}|b{0,2})$').firstMatch(note);
  if (m == null) return note;
  final shown = note.replaceAll('#', '♯').replaceAll('b', '♭');
  final local = localNoteName(context, m[1]!, shown.substring(1));
  return local == shown ? shown : '$shown ($local)';
}

/// Six strings across (string 1 on top, as in tab), the fret window along,
/// inlay dots at 3 5 7 9 12, fret numbers below, marks as filled circles.
class FretboardPainter extends CustomPainter {
  FretboardPainter({
    required this.window,
    required this.marks,
    required this.palette,
    required this.labelStyle,
  });

  final (int, int) window;
  final List<FretMark> marks;
  final OstinatoPalette palette;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final (first, last) = window;
    // An open-string column (fret 0) sits left of the nut.
    final columns = last - first + 1;
    const labelBand = 16.0;
    final top = 8.0, bottom = size.height - labelBand;
    final left = 18.0, right = size.width - 8;
    final colW = (right - left) / columns;
    final rowH = (bottom - top) / 5;
    final line = Paint()
      ..color = palette.outline
      ..strokeWidth = 1.2;
    final board = Paint()..color = palette.glassStart;
    canvas.drawRect(Rect.fromLTRB(left, top, right, bottom), board);
    // Frets: vertical lines; the nut is thick when fret 0 is shown.
    for (var i = 0; i <= columns; i++) {
      final x = left + i * colW;
      final nut = first == 0 && i == 1;
      canvas.drawLine(
        Offset(x, top),
        Offset(x, bottom),
        nut
            ? (Paint()
                ..color = palette.ink
                ..strokeWidth = 3.5)
            : line,
      );
    }
    // Strings: 1 (thin, top) … 6 (thick, bottom).
    for (var s = 1; s <= 6; s++) {
      final y = top + (s - 1) * rowH;
      canvas.drawLine(
        Offset(left, y),
        Offset(right, y),
        Paint()
          ..color = palette.inkSoft
          ..strokeWidth = 0.8 + (s - 1) * 0.35,
      );
    }
    double cx(int fret) => left + (fret - first + 0.5) * colW;
    final inlay = Paint()..color = palette.divider;
    for (final f in const [3, 5, 7, 9, 15]) {
      if (f >= first && f <= last && f > 0) {
        canvas.drawCircle(Offset(cx(f), (top + bottom) / 2), 4, inlay);
      }
    }
    if (12 >= first && 12 <= last) {
      canvas.drawCircle(Offset(cx(12), top + rowH * 1.5), 4, inlay);
      canvas.drawCircle(Offset(cx(12), top + rowH * 3.5), 4, inlay);
    }
    for (var f = first; f <= last; f++) {
      final tp = TextPainter(
        text: TextSpan(text: '$f', style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx(f) - tp.width / 2, bottom + 3));
    }
    final dot = Paint()..color = palette.primary;
    for (final m in marks) {
      canvas.drawCircle(
        Offset(cx(m.fret), top + (m.string - 1) * rowH),
        rowH * 0.42,
        dot,
      );
    }
  }

  @override
  bool shouldRepaint(FretboardPainter old) =>
      old.window != window ||
      old.palette != palette ||
      old.marks.length != marks.length ||
      [
        for (var i = 0; i < marks.length; i++) old.marks[i] != marks[i],
      ].any((x) => x);
}

UiCopy _valueCopy(String v) => switch (v) {
  'whole' => DrillCopy.valueWhole,
  'half' => DrillCopy.valueHalf,
  'dottedQuarter' => DrillCopy.valueDottedQuarter,
  'quarter' => DrillCopy.valueQuarter,
  'eighthPair' => DrillCopy.valueEighthPair,
  'eighth' => DrillCopy.valueEighth,
  'quarterRest' => DrillCopy.valueQuarterRest,
  'halfRest' => DrillCopy.valueHalfRest,
  kTie => DrillCopy.valueTie,
  _ => throw ArgumentError.value(v, 'value'),
};

/// A degree's button label: `3 · E (Mi)`.
String _degreeLabel(BuildContext context, DrillEntry e, String degree) {
  final note = majorScale(e.key!)[int.parse(degree) - 1].name;
  return '$degree · ${drillNoteName(context, note)}';
}

/// What a written answer reads as, for "your answer · expected".
String writtenLabel(BuildContext context, DrillEntry e, List<String> written) =>
    e.kind == DrillEntryKind.rhythm
    ? written.map((v) => uiText(context, _valueCopy(v))).join(' · ')
    : written
          .map(
            (d) => drillNoteName(
              context,
              majorScale(e.key!)[int.parse(d) - 1].name,
            ),
          )
          .join(' – ');

/// F2.6d entry: rhythm values or melody degrees, with Undo / Clear / Check.
/// The given first note of a melody cannot be removed.
class DictationInput extends StatefulWidget {
  const DictationInput({
    super.key,
    required this.entry,
    required this.enabled,
    required this.onSubmit,
  });

  final DrillEntry entry;
  final bool enabled;
  final ValueChanged<List<String>> onSubmit;

  @override
  State<DictationInput> createState() => _DictationInputState();
}

class _DictationInputState extends State<DictationInput> {
  late final List<String> _entered = List.of(widget.entry.given);

  DrillEntry get _e => widget.entry;
  bool get _rhythm => _e.kind == DrillEntryKind.rhythm;

  bool _canAdd(String v) => _rhythm
      ? rhythmFits(_entered, v, bars: _e.bars)
      : _entered.length < _e.length;

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final muted = hankenText(
      size: OstinatoType.small,
      color: palette.textMuted,
    );
    final complete = _e.complete(_entered);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_rhythm)
          Wrap(
            key: const Key('drill-written'),
            spacing: OstinatoSpace.xsPlus,
            runSpacing: OstinatoSpace.xsPlus,
            children: [
              for (final v in _entered)
                Chip(label: Text(uiText(context, _valueCopy(v)))),
            ],
          )
        else
          AspectRatio(
            aspectRatio: 2.4,
            child: CustomPaint(
              key: const Key('drill-written'),
              painter: DrillStaffPainter(
                staff: DrillStaff(
                  clef: 'treble',
                  notes: [
                    for (final d in _entered) _e.pitches[int.parse(d) - 1],
                  ],
                  keySignature: _e.keySignature,
                ),
                palette: palette,
              ),
            ),
          ),
        const SizedBox(height: OstinatoSpace.xsPlus),
        Text(
          _rhythm
              ? uiText(
                  context,
                  DrillCopy.beatsWritten,
                  values: {
                    'v0': appDecimal(
                      context,
                      rhythmLength(_entered),
                      rhythmLength(_entered) % 1 == 0 ? 0 : 1,
                    ),
                    'v1': _e.bars * 4,
                  },
                )
              : uiText(
                  context,
                  DrillCopy.notesWritten,
                  values: {'v0': _entered.length, 'v1': _e.length},
                ),
          key: const Key('drill-written-count'),
          style: muted,
        ),
        const SizedBox(height: OstinatoSpace.smPlus),
        Wrap(
          spacing: OstinatoSpace.sm,
          runSpacing: OstinatoSpace.sm,
          children: [
            for (final v in [..._e.palette, if (_e.ties) kTie])
              OutlinedButton(
                key: Key(v == kTie ? 'drill-add-tie' : 'drill-add-$v'),
                onPressed: widget.enabled && _canAdd(v)
                    ? () => setState(() => _entered.add(v))
                    : null,
                child: Text(
                  _rhythm
                      ? uiText(context, _valueCopy(v))
                      : _degreeLabel(context, _e, v),
                ),
              ),
          ],
        ),
        const SizedBox(height: OstinatoSpace.smPlus),
        Row(
          children: [
            TextButton(
              key: const Key('drill-undo'),
              onPressed: widget.enabled && _entered.length > _e.given.length
                  ? () => setState(_entered.removeLast)
                  : null,
              child: Text(uiText(context, DrillCopy.undo)),
            ),
            TextButton(
              key: const Key('drill-clear'),
              onPressed: widget.enabled && _entered.length > _e.given.length
                  ? () => setState(() {
                      _entered
                        ..clear()
                        ..addAll(_e.given);
                    })
                  : null,
              child: Text(uiText(context, DrillCopy.clear)),
            ),
            const Spacer(),
            FilledButton(
              key: const Key('drill-check'),
              onPressed: widget.enabled && complete
                  ? () => widget.onSubmit(List.of(_entered))
                  : null,
              child: Text(uiText(context, DrillCopy.check)),
            ),
          ],
        ),
      ],
    );
  }
}
