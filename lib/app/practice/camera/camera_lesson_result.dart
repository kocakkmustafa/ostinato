import 'package:flutter/material.dart';

import '../../account_connection.dart';
import '../../content.dart';
import '../../design/app_scope.dart';
import '../../screens/review_screen.dart';
import '../../session_store.dart';

/// Makes the store for an account; tests inject a temp directory.
typedef SessionStoreFactory = SessionStore Function(String? accountUserId);

SessionStore _defaultStore(String? accountUserId) =>
    SessionStore(accountUserId: accountUserId);

/// Reads the last record, then writes [current]. Only a previous record of
/// the SAME lesson is returned (another lesson's record is not "previous"
/// here). A failed write does not stop the review: it is
/// reported through [FlutterError.reportError]; a failed read still surfaces
/// to the review's error line.
Future<PersistedSession?> _readThenSave(
  SessionStore store,
  String lessonId,
  PersistedSession current,
) async {
  PersistedSession? previous;
  Object? readError;
  StackTrace? readStack;
  try {
    previous = await store.lastSession();
  } catch (e, st) {
    readError = e;
    readStack = st;
  }
  try {
    await store.save(current);
  } catch (e, st) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: e,
        stack: st,
        library: 'camera lesson result',
        context: ErrorDescription('while saving the session summary'),
      ),
    );
  }
  if (readError != null) {
    Error.throwWithStackTrace(readError, readStack!);
  }
  return previous?.lessonId == lessonId ? previous : null;
}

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
  final previous = _readThenSave(
    store,
    lessonId,
    PersistedSession.fromSummary(
      disciplineId: disciplineId,
      lessonId: lessonId,
      summary: summary,
      completedAt: DateTime.now(),
    ),
  );
  // The review shows a failed read; until it is built nobody listens, and the
  // error would count as unhandled.
  previous.ignore();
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
      builder: (_) => ReviewScreenRoute(
        disciplineId: disciplineId,
        disciplineName: guitar?.displayName ?? 'Guitar',
        instrumentGap: guitar?.instrumentSpecificGap ?? '',
        lessonId: lessonId,
        lessonName: title,
        summary: summary,
        previousSession: previous,
        onDone: () => navigator.pop(),
      ),
    ),
  );
}
