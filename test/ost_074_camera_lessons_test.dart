// OST-074 (decision B4), result half: the two guitar setup camera lessons
// write one session summary when the hold time ends and show the review.
// The release flag `ostinatoCameraLessonsOpen` stays false; these tests
// inject `cameraLessonsOpen: true` with scripted camera fakes, so the claim
// is "the path works end to end", never "the camera works".
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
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
    _frames.add(PoseFrame(tUs: _tUs, trunkTiltDeg: tiltDeg));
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
Future<void> _ioSettle(WidgetTester tester) async {
  // Real IO turns and fake-zone continuations alternate until the file lands.
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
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

List<Map<String, Object?>> _lines(Directory dir) {
  final f = File('${dir.path}/sessions.jsonl');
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
  }) => practiceHost(
    V1LessonReaderScreen(
      lesson: gtr.lesson(id)!,
      checks: _MemoryChecks(),
      cameraLessonsOpen: true,
      cameraSource: source == null ? null : () => source,
      mirrorCamera: mirror == null ? null : () => mirror,
      sessionStore: dir == null ? null : _storeIn(dir),
    ),
  );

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
      await tester.pump(const Duration(seconds: 60));
      await tester.pump();
      expect(source.stops, 1);
      await _ioSettle(tester);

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

      // Done returns to the lesson reader, not the app root.
      await tester.tap(find.bySemanticsLabel('Done').first);
      await tester.pumpAndSettle();
      expect(find.byType(V1LessonReaderScreen), findsOneWidget);
      expect(find.byType(ReviewScreenRoute), findsNothing);
    });
  });

  group('OST-074 $_hand: hold ends -> nothing read -> review', () {
    testWidgets('saves sampleCount 0 and shows the review', (tester) async {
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

      expect(find.byType(ReviewScreenRoute), findsOneWidget);
      final saved = _lines(dir);
      expect(saved, hasLength(1));
      expect(saved.single['lessonId'], _hand);
      expect(saved.single['elapsedSeconds'], 30);
      expect(saved.single['sampleCount'], 0);
      expect(saved.single['outCount'], 0);

      await tester.tap(find.bySemanticsLabel('Done').first);
      await tester.pumpAndSettle();
      expect(find.byType(V1LessonReaderScreen), findsOneWidget);
    });
  });

  group('OST-074: what is stored', () {
    testWidgets('exact keys; only sessions.jsonl in the directory', (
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
      await tester.pump(const Duration(seconds: 60));
      await tester.pump(const Duration(seconds: 60));
      await _ioSettle(tester);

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
      expect(names, ['sessions.jsonl']);
    });
  });

  group('OST-074: release flag closed', () {
    test('the real flag is false', () {
      expect(ostinatoCameraLessonsOpen, isFalse);
    });

    for (final id in [_sitting, _hand]) {
      testWidgets('$id: no camera code, no channel call, nothing saved', (
        tester,
      ) async {
        _tall(tester);
        final calls = _watchChannels();
        final dir = _tempDir();
        var made = 0;
        await tester.pumpWidget(
          practiceHost(
            V1LessonReaderScreen(
              lesson: gtr.lesson(id)!,
              checks: _MemoryChecks(),
              // cameraLessonsOpen left at its real default.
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
        expect(find.byKey(const Key('v1-reader-camera')), findsNothing);
        expect(find.byKey(const Key('v1-reader-mirror')), findsNothing);
        await tester.pump(const Duration(seconds: 90));
        await _ioSettle(tester);
        expect(made, 0);
        expect(calls, isEmpty);
        expect(dir.listSync(), isEmpty);
      });
    }
  });
}
