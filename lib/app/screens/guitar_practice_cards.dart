import 'package:flutter/material.dart';

import '../account_connection.dart';
import '../app_locale.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/widgets.dart';
import '../guitar_session_preparation.dart';
import '../practice/loop/practice_outcome.dart';
import '../practice/loop/v1_course_copy.dart';
import '../practice/loop/v1_practice_list_screen.dart';
import '../retention/weekly_goal.dart';
import '../retention/weekly_goal_store.dart';
import '../ui_copy.dart';
import 'guitar_note_observation_screen.dart';
import 'v1_home_copy.dart';

/// Optional single-note practice: the note observation tool (v1 guitar page).
class NoteObservationCard extends StatelessWidget {
  const NoteObservationCard({super.key, this.preparation});

  final GuitarSessionPreparation? preparation;

  @override
  Widget build(BuildContext context) => GlassCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          localized(
            context,
            'Optional single-note practice',
            'İsteğe bağlı tek nota pratiği',
          ),
          style: hankenText(size: OstinatoType.title, weight: FontWeight.w600),
        ),
        const SizedBox(height: OstinatoSpace.smMinus),
        Text(
          uiText(context, V1HomeCopy.noteToolBody),
          style: hankenText(size: OstinatoType.captionPlus, height: 1.5),
        ),
        TextButton.icon(
          key: const Key('guitar-note-observation-entry'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  GuitarNoteObservationScreen(preparation: preparation),
            ),
          ),
          icon: const Icon(Icons.music_note_outlined),
          label: Text(
            localized(context, 'Open note observation', 'Nota gözlemini aç'),
          ),
        ),
      ],
    ),
  );
}

/// Opens one lesson of the guitar course over its list, with the same weekly
/// goal wiring as the course itself (O2-078: the posture pages end here).
Future<void> openGuitarLesson(BuildContext context, String lessonId) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => V1PracticeListScreen(
          openLessonId: lessonId,
          onSessionFinished: _weeklyGoal(
            AccountScope.maybeOf(context)?.currentUserId,
          ),
        ),
      ),
    );

/// F5.2: a measured run counts toward the weekly goal (≥60 s listening,
/// ≥1 heard note). A failed write must not interrupt the result screen.
void Function(PracticeSessionFinished) _weeklyGoal(String? accountId) =>
    (e) => WeeklyGoalStore(accountUserId: accountId)
        .recordPracticeSession(
          MeasuredPracticeSession(
            course: PracticeCourse.guitar,
            activeDuration: e.activeDuration,
            heardEvents: e.heardEvents,
            lessonId: e.lessonId,
          ),
        )
        .then<void>((_) {}, onError: (_) {});

/// Ölçülü pratik kartı (v1 metni C1, kurucu 2026-11-01): gitar sayfasının
/// birincil kartı. Düğme ilk geçilmemiş açık dersi doğrudan açar; ikinci
/// düğme v1 kursunun tam listesini (seviye → modül → ders) açar.
class MeasuredPracticeCard extends StatelessWidget {
  const MeasuredPracticeCard({super.key});

  @override
  Widget build(BuildContext context) {
    final accountId = AccountScope.maybeOf(context)?.currentUserId;
    return GlassCard(
      key: const Key('measured-practice-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            uiText(context, V1HomeCopy.measuredTitle),
            style: hankenText(
              size: OstinatoType.title,
              weight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: OstinatoSpace.smMinus),
          Text(
            uiText(context, V1HomeCopy.measuredBody),
            style: hankenText(size: OstinatoType.captionPlus, height: 1.5),
          ),
          TextButton.icon(
            key: const Key('guitar-measured-practice-entry'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => V1PracticeListScreen(
                  startNext: true,
                  onSessionFinished: _weeklyGoal(accountId),
                ),
              ),
            ),
            icon: const Icon(Icons.graphic_eq),
            label: Text(uiText(context, V1HomeCopy.startNext)),
          ),
          TextButton.icon(
            key: const Key('guitar-course-entry'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => V1PracticeListScreen(
                  onSessionFinished: _weeklyGoal(accountId),
                ),
              ),
            ),
            icon: const Icon(Icons.list_alt),
            label: Text(uiText(context, V1CourseCopy.title)),
          ),
        ],
      ),
    );
  }
}
