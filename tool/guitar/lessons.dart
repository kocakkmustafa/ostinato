// O2-143: every guitar and ear lesson, opened by the library itself. Only for
// `app.dart` beside it.
import 'package:flutter/material.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';

const _courses = ['gtr', 'ear'];

class OpenLessons extends StatefulWidget {
  const OpenLessons({super.key});

  @override
  State<OpenLessons> createState() => _OpenLessonsState();
}

class _OpenLessonsState extends State<OpenLessons> {
  late final Future<List<V1CourseCatalog>> _catalogs = Future.wait([
    for (final course in _courses) V1CourseCatalog.load(course: course),
  ]);
  String _wanted = '';

  void _open(V1CourseCatalog catalog, V1CourseLesson lesson) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => V1PracticeListScreen(
          course: lesson.lesson.course,
          openLessonId: lesson.id,
          paidFeaturesAvailable: false,
          checksFactory: (account) => DoorOpen(
            V1LessonCheckStore(accountUserId: account),
            gatesBefore(catalog, lesson.id),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('TRIAL: any lesson')),
    body: FutureBuilder(
      future: _catalogs,
      builder: (context, loaded) {
        if (loaded.hasError) return Text('${loaded.error}');
        final rows = [
          for (final catalog in loaded.data ?? const <V1CourseCatalog>[])
            for (final lesson in catalog.lessons)
              if (lesson.id.contains(_wanted)) (catalog, lesson),
        ];
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                key: const Key('trial-find'),
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'm18-06'),
                onChanged: (text) =>
                    setState(() => _wanted = text.trim().toLowerCase()),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final (catalog, lesson) = rows[i];
                  return ListTile(
                    key: Key('trial-${lesson.id}'),
                    title: Text(lesson.id),
                    subtitle: Text(lesson.lesson.title.of(context)),
                    onTap: () => _open(catalog, lesson),
                  );
                },
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// The lessons that have to be passed before [lessonId] can be opened.
Set<String> gatesBefore(V1CourseCatalog catalog, String lessonId) {
  final unit = V1CourseCatalog.unitIdOf(lessonId);
  return {
    for (final u in catalog.units)
      if (u.id == unit) ...u.requiredGateIds,
  };
}

/// The learner's own checks, with [gates] counting as passed on this page
/// only: nothing of it is written, and the lesson itself keeps its real state.
final class DoorOpen implements V1LessonChecks {
  const DoorOpen(this.real, this.gates);

  final V1LessonChecks real;
  final Set<String> gates;

  @override
  Future<Map<String, V1LessonCheck>> load() async {
    final own = await real.load();
    return {
      ...own,
      for (final id in gates)
        id: V1LessonCheck(
          lessonId: id,
          evidence: V1CheckEvidence.tunerCheck,
          at: DateTime.utc(2026, 12, 25),
        ),
    };
  }

  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) => real.record(lessonId, evidence, at: at);
}
