import 'package:flutter_test/flutter_test.dart';

/// Real-time ceiling. It only turns "never happened" into a failure with a
/// name; it is never the budget a passing run is measured against.
const Duration _eventCeiling = Duration(seconds: 30);

/// Alternates real time (file and transport IO) with fake time (widget timers)
/// until [event] completes. The wait ends on the event itself, so a loaded
/// machine only makes it slower; [what] names the event if it never arrives.
Future<void> pumpUntilEvent(
  WidgetTester tester,
  Future<void> event,
  String what,
) async {
  var done = false;
  Object? failure;
  event.then<void>(
    (_) => done = true,
    onError: (Object error, StackTrace _) {
      failure = error;
      done = true;
    },
  );
  await pumpUntilTrue(tester, () => done, what);
  if (failure != null) throw failure!;
}

/// Same alternation, ending on an observable state ([condition]) that the
/// code under test reaches by itself (a request recorded, a page unmounted, a
/// session cleared). Use it where there is no future to await.
Future<void> pumpUntilTrue(
  WidgetTester tester,
  bool Function() condition,
  String what,
) async {
  final clock = Stopwatch()..start();
  while (!condition()) {
    if (clock.elapsed > _eventCeiling) {
      fail('Never happened within 30 s of real time: $what');
    }
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    });
    await tester.pump(const Duration(milliseconds: 5));
  }
}
