import 'package:flutter/material.dart';

import '../app_locale.dart';
import '../design/ostinato_theme.dart';
import '../content.dart';
import '../design/app_scope.dart';
import '../design/ostinato_tokens.dart';
import '../design/text_row.dart';
import '../design/widgets.dart' show FocusBleed, FocusRing;
import '../ostinato_release_policy.dart';
import '../pieces/piece_copy.dart';
import '../practice/loop/v1_course_copy.dart';
import '../screens/instrument_screen.dart';
import '../screens/v1_home_copy.dart';
import '../tuner/tuner_copy.dart';
import '../ui_copy.dart';
import 'stage_copy.dart';
import 'stage_suggestion.dart';

/// OST-UX-05c: the "Another practice" layer. One suggestion line (hidden when
/// there is none), the instruments (guitar and ear training open; any other
/// instrument follows the existing "coming soon" page rule), the tuner and the
/// library.
/// Scrolls inside the layer; every row is at least 48 dp.
class OtherPracticeLayer extends StatelessWidget {
  const OtherPracticeLayer({
    super.key,
    required this.suggestion,
    required this.close,
    required this.openEar,
    required this.openTuner,
    this.openRepeat,
    this.openLibrary,
    this.openPieces,
    this.openGuitarCourses,
    this.openCourse,
    this.courses = ostinatoOpenedCourses,
  });

  /// O2-079: the bar that comes back. Null hides the row: there is none.
  final VoidCallback? openRepeat;

  final StageSuggestion? suggestion;

  /// Closes the layer (tapping guitar: the stage is already on it).
  final VoidCallback close;
  final VoidCallback openEar;
  final VoidCallback openTuner;

  /// O2-072: the library (old lessons, note tool, weekly goal). Null hides the
  /// row: there is no content to open.
  final VoidCallback? openLibrary;

  /// OS-48: the piece library. Null hides the row: it is closed.
  final VoidCallback? openPieces;

  /// O2-072: the guitar page with the old courses. Null hides the row.
  final VoidCallback? openGuitarCourses;

  /// Opens the lesson list of one of [courses]. Null hides those rows.
  final void Function(String course)? openCourse;

  /// The voice and the piano course, once their switch is on.
  final List<String> courses;

  static UiCopy suggestionCopy(StageSuggestionKind k) => switch (k) {
    StageSuggestionKind.pickUp => StageCopy.suggestPickUp,
    StageSuggestionKind.moveCloser => StageCopy.suggestMoveCloser,
    StageSuggestionKind.listenFirst => StageCopy.suggestListenFirst,
    StageSuggestionKind.slowDown => StageCopy.suggestSlowDown,
  };

  @override
  Widget build(BuildContext context) {
    final s = suggestion;
    final repo = context
        .getInheritedWidgetOfExactType<ContentRepositoryScope>()
        ?.repo;
    final others = repo == null
        ? const <Discipline>[]
        : repo.disciplines
              .where(
                (d) =>
                    d.status == 'live' &&
                    !ostinatoOpenInstruments.contains(d.id),
              )
              .toList();
    return SingleChildScrollView(
      key: const Key('stage-other-scroll'),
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
            uiText(context, StageCopy.handleOther),
            style: hankenText(size: OstinatoType.lead, weight: FontWeight.w600),
          ),
          if (s != null) ...<Widget>[
            const SizedBox(height: OstinatoSpace.sm),
            Text(
              uiText(context, suggestionCopy(s.kind)),
              key: const Key('stage-suggestion'),
              style: hankenText(size: OstinatoType.body),
            ),
          ],
          const SizedBox(height: OstinatoSpace.sm),
          if (openRepeat case final open?)
            _row(
              'stage-repeat-entry',
              uiText(context, NextDayRepeatCopy.title),
              open,
              icon: Icons.replay,
            ),
          _row('stage-instr-guitar', uiText(context, StageCopy.guitar), close),
          if (ostinatoEarTrainingOpen)
            _row(
              'stage-instr-ear',
              uiText(context, V1HomeCopy.earCardTitle),
              openEar,
            ),
          if (openCourse case final open?)
            for (final course in courses)
              _row(
                'stage-instr-$course',
                uiText(context, V1CourseCopy.titleOf(course)),
                () => open(course),
              ),
          for (final d in others)
            _row(
              'stage-instr-${d.id}',
              catalogName(context, d.id, d.displayName),
              () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      InstrumentScreenRoute(discipline: d, fromLibrary: false),
                ),
              ),
            ),
          _row(
            'stage-tuner-entry',
            uiText(context, TunerCopy.title),
            openTuner,
            icon: Icons.tune,
          ),
          if (openPieces case final open?)
            _row(
              'stage-pieces-entry',
              uiText(context, PieceCopy.title),
              open,
              icon: Icons.queue_music,
            ),
          if (openLibrary case final open?)
            _row(
              'stage-library-entry',
              localized(context, 'Open the library', 'Kütüphaneyi aç'),
              open,
              icon: Icons.library_books_outlined,
            ),
          if (openGuitarCourses case final open?)
            _row(
              'stage-guitar-courses-entry',
              '${uiText(context, StageCopy.guitar)} · '
                  '${localized(context, 'Courses', 'Kurslar')}',
              open,
              icon: Icons.school_outlined,
            ),
        ],
      ),
    );
  }

  Widget _row(String key, String label, VoidCallback onTap, {IconData? icon}) =>
      Semantics(
        button: true,
        // OST-274: halka metni örtmesin; içerik yerinde (FocusBleed).
        child: FocusBleed(
          child: FocusRing(
            child: InkWell(
              key: Key(key),
              onTap: onTap,
              child: FocusBleed.inset(
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: TextRow(
                    gapBelow: OstinatoSpace.md,
                    children: <Widget>[
                      if (icon != null) ...<Widget>[
                        Icon(icon, size: 20),
                        const SizedBox(width: OstinatoSpace.sm),
                      ],
                      Expanded(
                        child: Text(
                          label,
                          style: hankenText(
                            size: OstinatoType.bodyPlus,
                            weight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
