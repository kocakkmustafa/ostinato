import 'package:flutter/material.dart';

import '../../account_connection.dart';
import '../../content.dart';
import '../../design/app_scope.dart';
import '../../design/ostinato_theme.dart' show InstrumentHues;
import '../../screens/review_screen.dart';
import '../../session_store.dart';

/// Makes the store for an account; tests inject a temp directory.
typedef SessionStoreFactory = SessionStore Function(String? accountUserId);

SessionStore _defaultStore(String? accountUserId) =>
    SessionStore(accountUserId: accountUserId);

/// The end of a camera lesson's hold: only the summary (counts, never a
/// frame or image) is written to the session store, then the review replaces
/// the hold screen. The review's Done returns to the lesson reader.
void finishCameraLesson(
  BuildContext context, {
  required String lessonId,
  required String title,
  required SessionSummary summary,
  SessionStoreFactory? sessionStore,
}) {
  const disciplineId = 'guitar';
  final String? account = AccountScope.maybeOf(context)?.currentUserId;
  final store = (sessionStore ?? _defaultStore)(account);
  final previous = readPreviousThenSave(
    store,
    PersistedSession.fromSummary(
      disciplineId: disciplineId,
      lessonId: lessonId,
      summary: summary,
      completedAt: DateTime.now(),
    ),
  );
  Discipline? guitar;
  final scope = context
      .dependOnInheritedWidgetOfExactType<ContentRepositoryScope>();
  if (scope != null) {
    for (final d in scope.repo.disciplines) {
      if (d.id == disciplineId) guitar = d;
    }
  }
  final NavigatorState navigator = Navigator.of(context);
  navigator.pushReplacement(
    MaterialPageRoute<void>(
      builder: (_) => ReviewScreenRoute.v1(
        disciplineId: disciplineId,
        disciplineName: guitar?.displayName ?? 'Guitar',
        instrumentGap: guitar?.instrumentSpecificGap ?? '',
        lessonId: lessonId,
        lessonName: title,
        hue: InstrumentHues.of(disciplineId),
        summary: summary,
        previousSession: previous,
        onDone: () => navigator.pop(),
      ),
    ),
  );
}
