// OST-074 (decision B4), result half: the two guitar setup camera lessons
// write one session summary when the hold time ends and show the review.
// The tests inject scripted camera fakes (O2-078: no flag), so the claim
// is "the path works end to end", never "the camera works".
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/practice/camera/camera_hold_screen.dart';
import 'package:ostinato/app/practice/camera/mirror_camera.dart';
import 'package:ostinato/app/practice/camera/mirror_hold_screen.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/screens/review_screen.dart';
import 'package:ostinato/app/session_store.dart';
import 'package:ostinato_posture/ostinato_posture.dart';

import 'support/practice_host.dart';

final class _MemoryChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async => V1LessonCheck(
    lessonId: lessonId,
    evidence: evidence,
    at: at ?? DateTime.utc(2026, 12, 12),
  );
}

final class _ScriptSource implements PoseSource {
  final _frames = StreamController<PoseFrame>.broadcast(sync: true);
  final _status = StreamController<SurfaceState>.broadcast(sync: true);
  int starts = 0;
  int stops = 0;
  int _tUs = 0;
  bool get listening => _frames.hasListener;
  @override
  Stream<PoseFrame> get frames => _frames.stream;
  @override
  Stream<SurfaceState> get status => _status.stream;
  @override
  Future<void> start() async => starts++;
  @override
  Future<void> stop() async => stops++;
  void push(double? tiltDeg) {
    _tUs += 100000;
    _frames.add(
      PoseFrame(tUs: _tUs, trunkTiltDeg: tiltDeg, torso: TorsoView.clear),
    );
  }
}

final class _ScriptMirror implements MirrorCamera {
  int opens = 0;
  int closes = 0;
  @override
  Future<SurfaceState?> open() async {
    opens++;
    return null;
  }

  @override
  Widget preview() => const SizedBox(key: Key('script-preview'), height: 40);
  @override
  Future<void> close() async => closes++;
}

/// A store whose write always fails (reads work).
final class _FailingStore extends SessionStore {
  _FailingStore({super.directoryProvider});
  @override
  Future<void> save(PersistedSession session) =>
      Future<void>.error(const FileSystemException('disk full'));
}

List<String> _watchChannels() {
  final calls = <String>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final name in const [
    'motion_camera/control',
    'flutter.baseflow.com/permissions/methods',
    'plugins.flutter.io/camera',
  ]) {
    messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
      calls.add('$name ${call.method}');
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(MethodChannel(name), null),
    );
  }
  return calls;
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const _sitting = 'gtr-s1-m01-02';
const _hand = 'gtr-s1-m01-03';

Directory _tempDir() {
  final dir = Directory.systemTemp.createTempSync('ost074-');
  addTearDown(() => dir.deleteSync(recursive: true));
  return dir;
}

SessionStore Function(String?) _storeIn(Directory dir) =>
    (account) => SessionStore(
      directoryProvider: () async => dir,
      accountUserId: account,
    );

/// Lets the real file IO of the store finish (the widget zone is fake).
Future<void> _ioSettle(WidgetTester tester, {bool Function()? until}) async {
  // Real IO turns and fake-zone continuations alternate until the file lands.
  // The first 20 turns always run. With [until], the turns go on (up to
  // about 10 s of real time) until what the test expects has landed: on a
  // busy CI machine a read and a write can take longer than 20 turns.
  for (var i = 0; i < 20 || (until != null && i < 500 && !until()); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

bool _lastSessionCardShown() {
  final card = find.byKey(const Key('review-last-session-note'));
  return card.evaluate().isNotEmpty;
}

/// The hold screen subscribes after its posture contract (an asset) loads.
Future<void> _listening(WidgetTester tester, _ScriptSource source) async {
  for (var i = 0; i < 100 && !source.listening; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  expect(source.listening, isTrue);
}

List<Map<String, Object?>> _lines(Directory dir, [String id = 'local']) {
  final f = File('${dir.path}/camera_summaries/$id.jsonl');
  if (!f.existsSync()) return const [];
  return [
    for (final l in const LineSplitter().convert(f.readAsStringSync()))
      jsonDecode(l) as Map<String, Object?>,
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late V1CourseCatalog gtr;
  setUpAll(() async {
    gtr = await V1CourseCatalog.load();
    // Warm the asset cache outside the fake-async zone.
    await loadGuitarPostureContract();
  });

  Widget reader(
    String id, {
    _ScriptSource? source,
    _ScriptMirror? mirror,
    Directory? dir,
    SessionStore Function(String?)? store,
    Widget Function(Widget child)? wrap,
  }) =>
      // Scopes sit above the app (above the navigator), as in the real app.
      (wrap ?? (w) => w)(
        practiceHost(
          V1LessonReaderScreen(
            lesson: gtr.lesson(id)!,
            checks: _MemoryChecks(),
            cameraSource: source == null ? null : () => source,
            mirrorCamera: mirror == null ? null : () => mirror,
            sessionStore: store ?? (dir == null ? null : _storeIn(dir)),
          ),
        ),
      );

  /// Opens the hold and delivers one in-band frame (it starts the timer).
  Future<void> openSitting(WidgetTester tester, _ScriptSource source) async {
    await tester.tap(find.byKey(const Key('v1-reader-camera')));
    await tester.pumpAndSettle();
    await _listening(tester, source);
    source.push(0);
    await tester.pump();
  }

  /// A minute with a picture in every second, nobody in view: only a second
  /// with a picture counts, and an empty one adds no reading.
  Future<void> minute(WidgetTester tester, _ScriptSource source) async {
    for (var i = 0; i < 60; i++) {
      source.push(null);
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Future<void> runOut(
    WidgetTester tester,
    _ScriptSource source, {
    bool Function()? until,
  }) async {
    await minute(tester, source);
    await tester.pump();
    await _ioSettle(tester, until: until);
  }

  group('OST-074 $_sitting: hold ends -> summary saved -> review', () {
    testWidgets('counts measured frames, saves them, shows the review', (
      tester,
    ) async {
      _tall(tester);
      final dir = _tempDir();
      // A previous session, so the review can show its card.
      final previous = PersistedSession(
        schemaVersion: 1,
        disciplineId: 'guitar',
        lessonId: _sitting,
        completedAt: DateTime.utc(2026, 12, 1),
        elapsedSeconds: 60,
        sampleCount: 5,
        outCount: 1,
      );
      File(
        '${dir.path}/sessions.jsonl',
      ).writeAsStringSync('${jsonEncode(previous.toJson())}\n');
      final source = _ScriptSource();
      await tester.pumpWidget(reader(_sitting, source: source, dir: dir));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('v1-reader-camera')));
      await tester.pumpAndSettle();
      expect(find.byType(CameraHoldScreen), findsOneWidget);

      // Two frames inside the band, two clearly leaning, one no person.
      await _listening(tester, source);
      source
        ..push(0)
        ..push(0)
        ..push(25)
        ..push(25)
        ..push(null);
      await tester.pump();
      await minute(tester, source);
      await tester.pump();
      expect(source.stops, 1);
      await _ioSettle(
        tester,
        until: () => _lines(dir).length == 2 && _lastSessionCardShown(),
      );

      expect(find.byType(ReviewScreenRoute), findsOneWidget);
      expect(find.byType(CameraHoldScreen), findsNothing);
      final saved = _lines(dir);
      expect(saved, hasLength(2));
      final line = saved.last;
      expect(line['disciplineId'], 'guitar');
      expect(line['lessonId'], _sitting);
      expect(line['elapsedSeconds'], 60);
      expect(line['sampleCount'], 4);
      expect(line['outCount'], 2);
      // The previous session card resolved from the earlier line.
      expect(find.byKey(const Key('review-last-session-note')), findsOneWidget);

      // O2-077: no share of the teachers' band, now or last time.
      expect(find.textContaining('band'), findsNothing);

      // Done returns to the lesson reader, not the app root.
      await tester.tap(find.bySemanticsLabel('Done').first);
      await tester.pumpAndSettle();
      expect(find.byType(V1LessonReaderScreen), findsOneWidget);
      expect(find.byType(ReviewScreenRoute), findsNothing);
    });
  });

  group('OST-074 $_hand: mirror reads nothing -> saves nothing, no review', () {
    testWidgets('time up: no line written, no review, time-up state', (
      tester,
    ) async {
      _tall(tester);
      final dir = _tempDir();
      final mirror = _ScriptMirror();
      await tester.pumpWidget(reader(_hand, mirror: mirror, dir: dir));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('v1-reader-mirror')));
      await tester.pumpAndSettle();
      expect(find.byType(MirrorHoldScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
      await tester.pump();
      expect(mirror.closes, 1);
      await _ioSettle(tester);

      expect(find.byType(ReviewScreenRoute), findsNothing);
      expect(find.byType(MirrorHoldScreen), findsOneWidget);
      expect(_lines(dir), isEmpty);
      expect(dir.listSync(recursive: true), isEmpty);
    });
  });

  group('OST-074: trunk lesson, account scope', () {
    testWidgets('signed-in: written to that account only', (tester) async {
      _tall(tester);
      final dir = _tempDir();
      const uid = '11111111-2222-3333-4444-555555555555';
      final source = _ScriptSource();
      await tester.pumpWidget(
        reader(
          _sitting,
          source: source,
          dir: dir,
          wrap: (w) =>
              AccountScope(connection: null, currentUserId: uid, child: w),
        ),
      );
      await tester.pumpAndSettle();
      await openSitting(tester, source);
      source.push(0);
      await tester.pump();
      await runOut(tester, source, until: () => _lines(dir, uid).length == 1);

      expect(_lines(dir), isEmpty); // not the guest journal
      final mine = _lines(dir, uid);
      expect(mine, hasLength(1));
      expect(mine.single['lessonId'], _sitting);
      final others = Directory('${dir.path}/accounts');
      expect(
        [for (final e in others.listSync()) e.path.split('/').last],
        [uid],
      );
    });
  });

  group('OST-074: review copy source', () {
    testWidgets('with ContentRepositoryScope: name and gap from the repo', (
      tester,
    ) async {
      _tall(tester);
      final repo = await tester.runAsync(ContentRepository.load);
      final cue = await tester.runAsync(CueTextResolver.load);
      final guitar = repo!.disciplines.firstWhere((d) => d.id == 'guitar');
      final dir = _tempDir();
      final source = _ScriptSource();
      await tester.pumpWidget(
        reader(
          _sitting,
          source: source,
          dir: dir,
          wrap: (w) =>
              ContentRepositoryScope(repo: repo, cueText: cue!, child: w),
        ),
      );
      await tester.pumpAndSettle();
      await openSitting(tester, source);
      await runOut(tester, source);
      expect(find.byType(ReviewScreenRoute), findsOneWidget);
      expect(
        find.textContaining(guitar.displayName.toUpperCase()),
        findsWidgets,
      );
      if (guitar.instrumentSpecificGap.isNotEmpty) {
        expect(find.textContaining(guitar.instrumentSpecificGap), findsWidgets);
      }
    });

    testWidgets('without the scope: the fallback values', (tester) async {
      _tall(tester);
      final dir = _tempDir();
      final source = _ScriptSource();
      await tester.pumpWidget(reader(_sitting, source: source, dir: dir));
      await tester.pumpAndSettle();
      await openSitting(tester, source);
      await runOut(tester, source);
      expect(find.byType(ReviewScreenRoute), findsOneWidget);
      expect(find.textContaining('GUITAR'), findsWidgets);
    });
  });

  group('OST-074: leaving early', () {
    testWidgets('back before time: nothing written, camera released', (
      tester,
    ) async {
      _tall(tester);
      final dir = _tempDir();
      final source = _ScriptSource();
      await tester.pumpWidget(reader(_sitting, source: source, dir: dir));
      await tester.pumpAndSettle();
      await openSitting(tester, source);
      source.push(0);
      await tester.pump(const Duration(seconds: 5));
      await tester.tap(find.byKey(const Key('camera-hold-back')));
      await tester.pumpAndSettle();
      await _ioSettle(tester);
      expect(find.byType(V1LessonReaderScreen), findsOneWidget);
      expect(source.stops, 1);
      expect(source.listening, isFalse);
      // The timer is gone: a long wait changes nothing.
      await tester.pump(const Duration(seconds: 120));
      await _ioSettle(tester);
      expect(_lines(dir), isEmpty);
      expect(find.byType(ReviewScreenRoute), findsNothing);
    });
  });

  group('OST-074: a failing write', () {
    testWidgets('no crash, review opens, the error is reported', (
      tester,
    ) async {
      _tall(tester);
      final dir = _tempDir();
      final reported = <FlutterErrorDetails>[];
      final old = FlutterError.onError;
      final source = _ScriptSource();
      try {
        await tester.pumpWidget(
          reader(
            _sitting,
            source: source,
            store: (account) =>
                _FailingStore(directoryProvider: () async => dir),
          ),
        );
        await tester.pumpAndSettle();
        FlutterError.onError = reported.add;
        await openSitting(tester, source);
        await runOut(tester, source, until: () => reported.isNotEmpty);
      } finally {
        FlutterError.onError = old;
      }
      expect(find.byType(ReviewScreenRoute), findsOneWidget);
      expect(reported, isNotEmpty);
      expect(reported.first.exception, isA<FileSystemException>());
    });
  });

  group('OST-074: one expiry, one line', () {
    testWidgets('extra time after expiry adds no second line', (tester) async {
      _tall(tester);
      final dir = _tempDir();
      final source = _ScriptSource();
      await tester.pumpWidget(reader(_sitting, source: source, dir: dir));
      await tester.pumpAndSettle();
      await openSitting(tester, source);
      source.push(0);
      await tester.pump();
      await runOut(tester, source, until: () => _lines(dir).length == 1);
      await tester.pump(const Duration(seconds: 120));
      await _ioSettle(tester);
      expect(_lines(dir), hasLength(1));
    });
  });

  group('OST-074: last-session card is per lesson', () {
    PersistedSession record(String lesson) => PersistedSession(
      schemaVersion: 1,
      disciplineId: 'guitar',
      lessonId: lesson,
      completedAt: DateTime.utc(2026, 12, 1),
      elapsedSeconds: 60,
      sampleCount: 5,
      outCount: 1,
    );

    testWidgets('another lesson\'s record is not shown as previous', (
      tester,
    ) async {
      _tall(tester);
      final dir = _tempDir();
      File('${dir.path}/sessions.jsonl').writeAsStringSync(
        '${jsonEncode(record('some-other-lesson').toJson())}\n',
      );
      final source = _ScriptSource();
      await tester.pumpWidget(reader(_sitting, source: source, dir: dir));
      await tester.pumpAndSettle();
      await openSitting(tester, source);
      await runOut(tester, source, until: () => _lines(dir).length == 2);
      expect(find.byType(ReviewScreenRoute), findsOneWidget);
      expect(find.byKey(const Key('review-last-session-note')), findsNothing);
      expect(_lines(dir), hasLength(2));
    });

    testWidgets('the same lesson\'s record is shown', (tester) async {
      _tall(tester);
      final dir = _tempDir();
      File(
        '${dir.path}/sessions.jsonl',
      ).writeAsStringSync('${jsonEncode(record(_sitting).toJson())}\n');
      final source = _ScriptSource();
      await tester.pumpWidget(reader(_sitting, source: source, dir: dir));
      await tester.pumpAndSettle();
      await openSitting(tester, source);
      await runOut(tester, source, until: _lastSessionCardShown);
      expect(find.byKey(const Key('review-last-session-note')), findsOneWidget);
    });
  });

  group('OST-074: what is stored', () {
    testWidgets('exact keys; only the summary file in the directory', (
      tester,
    ) async {
      _tall(tester);
      final dir = _tempDir();
      final source = _ScriptSource();
      await tester.pumpWidget(reader(_sitting, source: source, dir: dir));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('v1-reader-camera')));
      await tester.pumpAndSettle();
      await _listening(tester, source);
      source.push(0);
      await tester.pump();
      await minute(tester, source);
      await minute(tester, source);
      await _ioSettle(tester, until: () => _lines(dir).length == 1);

      final saved = _lines(dir);
      expect(saved, hasLength(1));
      expect(saved.single.keys.toSet(), {
        'v',
        'disciplineId',
        'lessonId',
        'completedAt',
        'elapsedSeconds',
        'sampleCount',
        'outCount',
      });
      final names = [
        for (final e in dir.listSync(recursive: true))
          e.path.substring(dir.path.length + 1),
      ];
      expect(names, ['camera_summaries', 'camera_summaries/local.jsonl']);
    });
  });

  group('OST-074: the camera waits for a tap', () {
    for (final id in [_sitting, _hand]) {
      testWidgets(
        '$id: open for 90 s, no camera, no channel call, nothing saved',
        (tester) async {
          _tall(tester);
          final calls = _watchChannels();
          final dir = _tempDir();
          var made = 0;
          await tester.pumpWidget(
            practiceHost(
              V1LessonReaderScreen(
                lesson: gtr.lesson(id)!,
                checks: _MemoryChecks(),
                cameraSource: () {
                  made++;
                  return _ScriptSource();
                },
                mirrorCamera: () {
                  made++;
                  return _ScriptMirror();
                },
                sessionStore: _storeIn(dir),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(
              Key(id == _sitting ? 'v1-reader-camera' : 'v1-reader-mirror'),
            ),
            findsOneWidget,
          );
          await tester.pump(const Duration(seconds: 90));
          await _ioSettle(tester);
          expect(made, 0);
          expect(calls, isEmpty);
          expect(dir.listSync(), isEmpty);
        },
      );
    }
  });
}
