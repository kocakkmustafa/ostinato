import 'package:flutter/material.dart';

import '../app_locale.dart';
import '../app_theme.dart';
import '../curriculum/v1_lesson.dart';
import '../design/busy.dart';
import '../design/large_text.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/text_row.dart';
import '../design/widgets.dart' show FocusBleed, FocusRing;
import '../drill/drill_copy.dart';
import '../practice/loop/shown_best.dart';
import '../practice/loop/v1_course_catalog.dart';
import '../practice/loop/v1_course_copy.dart';
import '../practice/loop/v1_paywall_copy.dart';
import '../practice/loop/v1_practice_catalog.dart';
import '../retention/weekly_goal.dart';
import '../screens/v1_home_copy.dart';
import '../test_flow/test_flow_copy.dart';
import '../ui_copy.dart';
import 'next_day_repeat.dart';
import 'next_day_repeat_screen.dart' show repeatResultCopy;
import 'path_summary.dart';
import 'stage_copy.dart';

/// What the "My path" layer shows: the summary of the stored records and the
/// weekly goal (null = no weekly row).
final class PathLayerData {
  const PathLayerData(
    this.catalog,
    this.summary,
    this.weekly, {
    this.repeats = const [],
  });
  final V1CourseCatalog catalog;
  final PathSummary summary;
  final WeeklyGoalStatus? weekly;

  /// O2-079: the bars played again on a later day, newest last.
  final List<RepeatLogEntry> repeats;
}

/// OST-UX-05d: "My path" (design 04, section 5.2): one scrolling, linear
/// list. Path (level > module > lesson) first, then History. Tappable: the
/// retry after a failed read and (OST-168) the rows of OPEN lessons, which lead
/// to the lesson list; locked rows are never buttons.
/// Locked / paid / not-measured are always words (and an icon), never only a
/// colour. History shows what [ShownBest] picks from the stored runs: no
/// points, badges or streaks.
class PathLayer extends StatefulWidget {
  const PathLayer({
    super.key,
    required this.load,
    this.onReady,
    this.onOpenLesson,
  });

  /// OST-168 (H-17): an OPEN lesson row is a button that calls this with the
  /// lesson id (the host opens the lesson list). Null = rows stay plain text.
  /// A LOCKED row is never a button (no dead button) and reads as locked.
  final void Function(String lessonId)? onOpenLesson;

  /// Reads the records (throws on a read failure: not the same as empty).
  final Future<PathLayerData> Function() load;

  /// Called after the content (or the failure) has been drawn, so the host
  /// can move focus to the layer's first real item.
  final VoidCallback? onReady;

  @override
  State<PathLayer> createState() => _PathLayerState();
}

class _PathLayerState extends State<PathLayer> {
  late Future<PathLayerData> _future = _start();

  Future<PathLayerData> _start() {
    final f = widget.load();
    void ready() => WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onReady?.call();
    });
    f.then((_) => ready(), onError: (Object _) => ready());
    return f;
  }

  void _retry() {
    final next = _start();
    setState(() {
      _future = next;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<PathLayerData>(
    future: _future,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const SizedBox(
          key: Key('stage-path-loading'),
          height: OstinatoSize.loadingRow,
          child: Center(child: OstinatoBusy()),
        );
      }
      if (snap.hasError || snap.data == null) return _failed(context);
      return _content(context, snap.data!);
    },
  );

  Widget _failed(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      OstinatoSpace.lg,
      OstinatoSpace.lg,
      OstinatoSpace.lg,
      OstinatoSpace.md,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          uiText(context, StageCopy.pathReadFailed),
          key: const Key('stage-path-failed'),
          style: hankenText(size: OstinatoType.body),
        ),
        const SizedBox(height: OstinatoSpace.sm),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: TextButton(
            key: const Key('stage-path-retry'),
            onPressed: _retry,
            child: Text(uiText(context, StageCopy.tryAgain)),
          ),
        ),
      ],
    ),
  );

  Widget _content(BuildContext context, PathLayerData d) {
    final s = d.summary;
    final palette = OstinatoPalette.of(context);
    final next = s.next;
    final nextLesson = next == null ? null : d.catalog.lesson(next.lessonId);
    final why = next?.why;
    return SingleChildScrollView(
      key: const Key('stage-path-scroll'),
      padding: const EdgeInsets.fromLTRB(
        OstinatoSpace.lg,
        OstinatoSpace.lg,
        OstinatoSpace.lg,
        OstinatoSpace.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              uiText(context, StageCopy.handlePath),
              style: hankenText(
                size: OstinatoType.lead,
                weight: FontWeight.w600,
              ),
            ),
          ),
          if (nextLesson != null) ...<Widget>[
            const SizedBox(height: OstinatoSpace.sm),
            Text(
              '${uiText(context, V1CourseCopy.nextChip)}: '
              '${nextLesson.lesson.title.of(context)}',
              key: const Key('stage-path-next'),
              style: hankenText(
                size: OstinatoType.body,
                weight: FontWeight.w500,
              ),
            ),
            if (why != null)
              Padding(
                padding: const EdgeInsets.only(top: OstinatoSpace.xs),
                child: Text(
                  uiText(context, whyCopy(why)),
                  key: const Key('stage-path-why'),
                  style: hankenText(
                    size: OstinatoType.small,
                    color: palette.textMuted,
                  ),
                ),
              ),
          ],
          for (final level in s.levels) ..._level(context, d, level, next),
          const SizedBox(height: OstinatoSpace.lg),
          Semantics(
            header: true,
            child: Text(
              uiText(context, StageCopy.historyTitle),
              key: const Key('stage-history-title'),
              style: hankenText(
                size: OstinatoType.lead,
                weight: FontWeight.w600,
              ),
            ),
          ),
          ..._history(context, d),
        ],
      ),
    );
  }

  static UiCopy whyCopy(PathWhy w) => switch (w) {
    PathWhy.firstModule => StageCopy.whyFirstModule,
    PathWhy.gateMeasured => StageCopy.whyGateMeasured,
    PathWhy.gateNotMeasured => StageCopy.whyGateNotMeasured,
    PathWhy.gateAnswered => StageCopy.whyGateAnswered,
    PathWhy.earlierProgress => StageCopy.whyEarlierProgress,
  };

  List<Widget> _level(
    BuildContext context,
    PathLayerData d,
    PathLevel level,
    PathNext? next,
  ) => <Widget>[
    Padding(
      padding: const EdgeInsets.only(
        top: OstinatoSpace.lg,
        bottom: OstinatoSpace.xs,
      ),
      child: Semantics(
        header: true,
        child: Text(
          '${uiText(context, V1CourseCopy.levelTitle, values: {'v0': level.level})}'
          ' · ${uiText(context, V1CourseCopy.levelProgress, values: {'v0': level.done, 'v1': level.total})}',
          key: Key('stage-path-level-${level.level}'),
          style: hankenText(
            size: OstinatoType.bodyPlus,
            weight: FontWeight.w600,
          ),
        ),
      ),
    ),
    for (final u in level.units) _unit(context, d, u, next),
  ];

  String _unitTitle(BuildContext context, PathUnit u) {
    final module = u.module;
    if (module == null) {
      return uiText(
        context,
        switch (u.track) {
          'a' => V1CourseCopy.levelTestAcoustic,
          'b' => V1CourseCopy.levelTestElectric,
          _ => V1CourseCopy.levelTest,
        },
        values: {'v0': u.level},
      );
    }
    return uiText(
      context,
      switch (u.track) {
        'a' => V1CourseCopy.trackAcoustic,
        'b' => V1CourseCopy.trackElectric,
        _ => V1CourseCopy.moduleTitle,
      },
      values: {'v0': '$module${u.track?.toUpperCase() ?? ''}'},
    );
  }

  Widget _unit(
    BuildContext context,
    PathLayerData d,
    PathUnit u,
    PathNext? next,
  ) {
    final values = {'v0': u.done, 'v1': u.total};
    final line = switch (u.open) {
      V1UnitOpen.locked => uiText(context, V1CourseCopy.unitLocked),
      V1UnitOpen.openNotMeasured => uiText(
        context,
        V1CourseCopy.unitNotMeasured,
        values: values,
      ),
      V1UnitOpen.open || V1UnitOpen.openEarlierProgress => uiText(
        context,
        V1CourseCopy.unitOpen,
        values: values,
      ),
    };
    final title = _unitTitle(context, u);
    final sign = Icon(
      u.open == V1UnitOpen.locked
          ? Icons.lock_outline
          : u.done == u.total
          ? (u.heldSelfReport ? Icons.task_alt : Icons.check_circle)
          : Icons.menu_book_outlined,
    );
    final huge = hugeText(context);
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: PageStorageKey<String>('stage-path-unit-${u.id}'),
        initiallyExpanded: next?.unitId == u.id,
        tilePadding: EdgeInsets.zero,
        minTileHeight: 48,
        leading: huge ? null : sign,
        title: TextRow(
          children: <Widget>[
            if (huge) sign,
            Expanded(
              child: Text(
                title,
                key: Key('stage-path-unit-title-${u.id}'),
                style: hankenText(
                  size: OstinatoType.body,
                  weight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        subtitle: Text(
          line,
          key: Key('stage-path-unit-status-${u.id}'),
          style: monoText(),
        ),
        children: <Widget>[
          for (final l in u.lessons) _lessonRow(context, d, l),
        ],
      ),
    );
  }

  String _status(BuildContext context, V1Lesson lesson, PathLesson l) {
    final sign = lesson.tempoSign;
    return switch (l.status) {
      // A pass without a stored tempo says no tempo (never "♩=0").
      V1LessonStatus.completed when l.bpm != null => sign(
        localized(
          context,
          'COMPLETED · ♩={v0}',
          'TAMAMLANDI · ♩={v0}',
          values: {'v0': l.bpm},
        ),
      ),
      V1LessonStatus.passed when l.bpm != null => sign(
        localized(
          context,
          'PASSED · ♩={v0}',
          'GEÇİLDİ · ♩={v0}',
          values: {'v0': l.bpm},
        ),
      ),
      V1LessonStatus.completed ||
      V1LessonStatus.passed => localized(context, 'PASSED', 'GEÇİLDİ'),
      V1LessonStatus.played => localized(
        context,
        'TRIED ×{v0}',
        'DENENDİ ×{v0}',
        values: {'v0': l.runs},
      ),
      V1LessonStatus.open => localized(context, 'OPEN', 'AÇIK'),
      V1LessonStatus.locked => uiText(context, V1CourseCopy.statusLocked),
      V1LessonStatus.tuned => uiText(context, V1CourseCopy.statusTuned),
      V1LessonStatus.selfReported => uiText(
        context,
        V1CourseCopy.statusSelfReported,
      ),
      V1LessonStatus.drillPassed => uiText(context, DrillCopy.statusPassed),
      V1LessonStatus.testPassed => uiText(context, TestFlowCopy.statusPassed),
      V1LessonStatus.repeatWithMeasurement => uiText(
        context,
        V1CourseCopy.statusRepeat,
      ),
      V1LessonStatus.held => uiText(context, V1CourseCopy.statusHeld),
      V1LessonStatus.heldSelfReported => uiText(
        context,
        V1CourseCopy.statusHeldSelfReported,
      ),
    };
  }

  Widget _lessonRow(BuildContext context, PathLayerData d, PathLesson l) {
    final palette = OstinatoPalette.of(context);
    final lesson = d.catalog.lesson(l.id)!;
    final title = lesson.lesson.title.of(context);
    final status = _status(context, lesson.lesson, l);
    final paid = l.paid ? uiText(context, V1PaywallCopy.membershipMark) : null;
    final next = l.isNext ? uiText(context, V1CourseCopy.nextChip) : null;
    final open = widget.onOpenLesson;
    final tappable = !l.locked && open != null;
    Widget wrap(Widget row) => tappable
        ? Semantics(
            button: true,
            // OST-274: halka metni örtmesin; içerik yerinde (FocusBleed).
            child: FocusBleed(
              child: FocusRing(
                child: InkWell(
                  onTap: () => open(l.id),
                  child: FocusBleed.inset(row),
                ),
              ),
            ),
          )
        : row;
    return MergeSemantics(
      child: wrap(
        ConstrainedBox(
          key: Key('stage-path-lesson-${l.id}'),
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: OstinatoSpace.xs),
            child: TextRow(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(
                  l.locked ? Icons.lock_outline : Icons.circle_outlined,
                  size: 16,
                  color: palette.textMuted,
                ),
                const SizedBox(width: OstinatoSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        next == null ? title : '$next: $title',
                        style: hankenText(size: OstinatoType.body),
                      ),
                      Text(
                        status,
                        key: Key('stage-path-status-${l.id}'),
                        style: monoText(size: OstinatoType.caption),
                      ),
                    ],
                  ),
                ),
                if (paid != null) ...<Widget>[
                  const SizedBox(width: OstinatoSpace.sm),
                  Icon(Icons.lock_outline, size: 14, color: palette.textMuted),
                  const SizedBox(width: OstinatoSpace.hair),
                  Text(
                    paid,
                    key: Key('stage-path-paid-${l.id}'),
                    style: monoText(
                      size: OstinatoType.caption,
                      color: palette.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _pct(double? v) => v == null ? '–' : '${ShownBest.percent(v)}%';
  String _heardPct(double? v) =>
      v == null ? '–' : '${ShownBest.heardPercent(v)}%';

  /// Text scaled above 1.3x (the largest size the columns are made for).
  static bool _largeText(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3 + 0.05;

  /// One history row without columns: nothing has a fixed width, so no word is
  /// split; each label is read next to its value (one merged node, same order
  /// as the columns: title, details, heard, accuracy). Every row at large
  /// text, and separate highs at any size (O2-085-T2): under the shared column
  /// heads three highs would read as one result.
  Widget _stackedRow(
    PathHistoryRow r,
    String title,
    String extra,
    String heardLabel,
    double? heard,
    String accuracyLabel,
    double? accuracy,
    Color muted,
  ) {
    Widget pair(String label, String key, String value) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: monoText(size: OstinatoType.caption, color: muted),
        ),
        Text(
          value,
          key: Key(key),
          style: hankenText(size: OstinatoType.body),
        ),
      ],
    );
    return MergeSemantics(
      child: ConstrainedBox(
        key: Key('stage-history-row-${r.lessonId}'),
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: OstinatoSpace.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(title, style: hankenText(size: OstinatoType.body)),
              Text(extra, style: monoText(size: OstinatoType.caption)),
              Padding(
                padding: const EdgeInsets.only(top: OstinatoSpace.xs),
                child: Wrap(
                  spacing: OstinatoSpace.lg,
                  runSpacing: OstinatoSpace.xs,
                  children: <Widget>[
                    pair(
                      heardLabel,
                      'stage-history-heard-${r.lessonId}',
                      _heardPct(heard),
                    ),
                    pair(
                      accuracyLabel,
                      'stage-history-accuracy-${r.lessonId}',
                      _pct(accuracy),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _historyNote(BuildContext context, String name, UiCopy copy) =>
      Padding(
        padding: const EdgeInsets.only(top: OstinatoSpace.sm),
        child: Text(
          uiText(context, copy),
          key: Key('stage-history-note-$name'),
          style: hankenText(size: OstinatoType.body),
        ),
      );

  List<Widget> _history(BuildContext context, PathLayerData d) {
    final s = d.summary;
    final palette = OstinatoPalette.of(context);
    final empty = s.history.isEmpty && s.ear.lessonsPlayed == 0;
    // With no stored run and no practice entry there is nothing to count: no
    // weekly row either. O2-144: question sets and "done" are entries too.
    final weekly = empty && (d.weekly?.weeks.isEmpty ?? true) ? null : d.weekly;
    final out = <Widget>[];
    if (empty) {
      out.add(
        Padding(
          padding: const EdgeInsets.only(top: OstinatoSpace.sm),
          child: Text(
            uiText(context, StageCopy.historyEmpty),
            key: const Key('stage-history-empty'),
            style: hankenText(size: OstinatoType.body),
          ),
        ),
      );
    }
    if (s.history.isNotEmpty) {
      final heard = uiText(context, StageCopy.heardLabel);
      final accuracy = uiText(context, StageCopy.accuracyLabel);
      // OST-097 (DEN-AE-21): above 1.3x text the two fixed 76 / 84 dp columns
      // cannot hold their labels and values whole (they split words), so each
      // row stacks: title, details, then "label / value" pairs that wrap. Up
      // to 1.3x the columns, their keys and the reading order are unchanged.
      final stacked = _largeText(context);
      final bests = [for (final r in s.history) r.best];
      if (bests.any((b) => b is ShownAttempt && b.belowHighs)) {
        out.add(_historyNote(context, 'run', StageCopy.oneRunNote));
      }
      // How separate highs give way to one run depends on an old best tempo.
      final highs = bests.whereType<ShownHighs>().where((h) => !h.isEmpty);
      if (highs.any((h) => h.bpm != null)) {
        out.add(_historyNote(context, 'highs', StageCopy.highsNote));
      }
      if (highs.any((h) => h.bpm == null)) {
        out.add(
          _historyNote(context, 'highs-no-tempo', StageCopy.highsNoteNoTempo),
        );
      }
      if (!stacked && bests.any((b) => b is ShownAttempt)) {
        out.add(
          Padding(
            padding: const EdgeInsets.only(top: OstinatoSpace.sm),
            child: Row(
              key: const Key('stage-history-head'),
              children: <Widget>[
                const Expanded(child: SizedBox.shrink()),
                SizedBox(
                  width: OstinatoSize.columnNarrow,
                  child: Text(
                    heard,
                    textAlign: TextAlign.end,
                    style: monoText(
                      size: OstinatoType.caption,
                      color: palette.textMuted,
                    ),
                  ),
                ),
                SizedBox(
                  width: OstinatoSize.columnWide,
                  child: Text(
                    accuracy,
                    textAlign: TextAlign.end,
                    style: monoText(
                      size: OstinatoType.caption,
                      color: palette.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      for (final r in s.history) {
        final lesson = d.catalog.lesson(r.lessonId)?.lesson;
        final title = lesson?.title.of(context) ?? r.lessonId;
        String sign(String text) => lesson?.tempoSign(text) ?? text;
        String details(UiCopy? tempo, int? bpm) => <String>[
          localized(
            context,
            'TRIED ×{v0}',
            'DENENDİ ×{v0}',
            values: {'v0': r.runs},
          ),
          if (tempo != null) sign(uiText(context, tempo, values: {'v0': bpm})),
        ].join(' · ');
        final ShownAttempt best;
        final String extra;
        switch (r.best) {
          case final ShownHighs highs:
            out.add(
              _stackedRow(
                r,
                title,
                details(
                  highs.bpm == null ? null : StageCopy.bestTempo,
                  highs.bpm,
                ),
                uiText(context, StageCopy.highestHeard),
                highs.heard,
                uiText(context, StageCopy.highestAccuracy),
                highs.accuracy,
                palette.textMuted,
              ),
            );
            continue;
          case final ShownAttempt attempt:
            best = attempt;
            extra = details(
              attempt.passed
                  ? StageCopy.fastestPassedRun
                  : StageCopy.bestRunNotPassed,
              attempt.bpm,
            );
        }
        if (stacked) {
          out.add(
            _stackedRow(
              r,
              title,
              extra,
              heard,
              best.heard,
              accuracy,
              best.accuracy,
              palette.textMuted,
            ),
          );
          continue;
        }
        out.add(
          MergeSemantics(
            child: ConstrainedBox(
              key: Key('stage-history-row-${r.lessonId}'),
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: OstinatoSpace.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            title,
                            style: hankenText(size: OstinatoType.body),
                          ),
                          Text(
                            extra,
                            style: monoText(size: OstinatoType.caption),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: OstinatoSize.columnNarrow,
                      child: Text(
                        _heardPct(best.heard),
                        semanticsLabel: '$heard: ${_heardPct(best.heard)}',
                        key: Key('stage-history-heard-${r.lessonId}'),
                        textAlign: TextAlign.end,
                        style: hankenText(size: OstinatoType.body),
                      ),
                    ),
                    SizedBox(
                      width: OstinatoSize.columnWide,
                      child: Text(
                        _pct(best.accuracy),
                        semanticsLabel: '$accuracy: ${_pct(best.accuracy)}',
                        key: Key('stage-history-accuracy-${r.lessonId}'),
                        textAlign: TextAlign.end,
                        style: hankenText(size: OstinatoType.body),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
    }
    if (weekly != null) {
      out.add(
        Padding(
          padding: const EdgeInsets.only(top: OstinatoSpace.md),
          child: Text(
            uiText(
              context,
              StageCopy.weeklyLine,
              values: {'v0': weekly.credit, 'v1': weekly.goal},
            ),
            key: const Key('stage-history-weekly'),
            style: hankenText(size: OstinatoType.body),
          ),
        ),
      );
    }
    final repeats = [
      for (final r in d.repeats.reversed)
        if (d.catalog.lesson(r.lessonId)?.lesson case final lesson?)
          (
            lesson.title.of(context),
            V1PracticeCatalog.barNumber(lesson, r.bar),
            r,
          ),
    ];
    if (repeats.isNotEmpty) {
      out.add(
        Padding(
          padding: const EdgeInsets.only(top: OstinatoSpace.lg),
          child: Semantics(
            header: true,
            child: Text(
              uiText(context, NextDayRepeatCopy.logTitle),
              key: const Key('stage-history-repeat-title'),
              style: hankenText(
                size: OstinatoType.bodyPlus,
                weight: FontWeight.w600,
              ),
            ),
          ),
        ),
      );
    }
    for (final (i, (title, number, r)) in repeats.indexed) {
      final bar = uiText(
        context,
        NextDayRepeatCopy.logRow,
        values: {'v0': title, 'v1': number},
      );
      out.add(
        Padding(
          padding: const EdgeInsets.only(top: OstinatoSpace.sm),
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(bar, style: hankenText(size: OstinatoType.body)),
                Text(
                  uiText(context, repeatResultCopy(r.result)),
                  key: Key('stage-history-repeat-$i'),
                  style: hankenText(
                    size: OstinatoType.body,
                    color: palette.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (s.ear.lessonsPlayed > 0) {
      out
        ..add(const SizedBox(height: OstinatoSpace.lg))
        ..add(
          Semantics(
            header: true,
            child: Text(
              uiText(context, V1HomeCopy.earCardTitle),
              key: const Key('stage-history-ear-title'),
              style: hankenText(
                size: OstinatoType.bodyPlus,
                weight: FontWeight.w600,
              ),
            ),
          ),
        )
        ..add(
          Padding(
            padding: const EdgeInsets.only(top: OstinatoSpace.xs),
            child: Text(
              uiText(
                context,
                StageCopy.earLine,
                values: {'v0': s.ear.lessonsPlayed, 'v1': s.ear.runs},
              ),
              key: const Key('stage-history-ear'),
              style: hankenText(size: OstinatoType.body),
            ),
          ),
        );
    }
    return out;
  }
}
