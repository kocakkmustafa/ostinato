// OST-074 (decision B4), code half: the camera is open in exactly two guitar
// setup lessons, one test group per lesson id. The release flag
// `ostinatoCameraLessonsOpen` stays false; these tests inject
// `cameraLessonsOpen: true`, so the claim is "the path works end to end with
// a scripted camera", never "the camera works" or "nothing leaves the device"
// (that statement waits for the H1 network capture).
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/camera/camera_hold_screen.dart';
import 'package:ostinato/app/practice/camera/camera_lesson_copy.dart';
import 'package:ostinato/app/practice/camera/mirror_camera.dart';
import 'package:ostinato/app/practice/camera/mirror_hold_screen.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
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

/// Source files that make up the camera lessons' code path.
List<File> _cameraModuleFiles() => [
  File('lib/app/camera_session.dart'),
  File('lib/app/camera_pose_source.dart'),
  ...Directory(
    'lib/app/practice/camera',
  ).listSync().whereType<File>().where((f) => f.path.endsWith('.dart')),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late V1CourseCatalog gtr;
  setUpAll(() async => gtr = await V1CourseCatalog.load());

  group('OST-074 $_sitting (sitting lesson): trunk-tilt hint', () {
    testWidgets('step visible; permission only on the tap; numbers only', (
      tester,
    ) async {
      _tall(tester);
      final calls = _watchChannels();
      final source = _ScriptSource();
      await tester.pumpWidget(
        practiceHost(
          V1LessonReaderScreen(
            lesson: gtr.lesson(_sitting)!,
            checks: _MemoryChecks(),
            cameraLessonsOpen: true,
            cameraSource: () => source,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('v1-reader-camera')), findsOneWidget);
      expect(find.byKey(const Key('v1-reader-mirror')), findsNothing);
      expect(calls, isEmpty);

      await tester.tap(find.byKey(const Key('v1-reader-camera')));
      await tester.pumpAndSettle();
      expect(find.byType(CameraHoldScreen), findsOneWidget);
      expect(source.starts, 1);

      for (var i = 0; i < 3; i++) {
        source.push(20);
      }
      await tester.pump();
      final hint = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('camera-hold-hint')),
          matching: find.byType(Text),
        ),
      );
      // A range in degrees (teacher count, threshold, measured), no score.
      expect(hint.data, matches(RegExp(r'\d+°')));
      expect(find.textContaining('%'), findsNothing);
      expect(
        calls.where((c) => c.contains('camera/control')),
        isEmpty,
        reason: 'the scripted source replaces the device camera',
      );

      await tester.tap(find.byKey(const Key('camera-hold-back')));
      await tester.pumpAndSettle();
      expect(source.stops, 1);
    });
  });

  group('OST-074 $_hand (hand lesson): mirror only', () {
    testWidgets('step visible; opens only on the tap; releases on leaving', (
      tester,
    ) async {
      _tall(tester);
      final calls = _watchChannels();
      final mirror = _ScriptMirror();
      await tester.pumpWidget(
        practiceHost(
          V1LessonReaderScreen(
            lesson: gtr.lesson(_hand)!,
            checks: _MemoryChecks(),
            cameraLessonsOpen: true,
            mirrorCamera: () => mirror,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('v1-reader-mirror')), findsOneWidget);
      expect(find.byKey(const Key('v1-reader-camera')), findsNothing);
      expect(mirror.opens, 0);
      expect(calls, isEmpty);

      await tester.tap(find.byKey(const Key('v1-reader-mirror')));
      await tester.pumpAndSettle();
      expect(find.byType(MirrorHoldScreen), findsOneWidget);
      expect(mirror.opens, 1);
      expect(find.byKey(const Key('script-preview')), findsOneWidget);
      expect(find.text(CameraLessonCopy.mirrorLive.$1), findsOneWidget);
      expect(find.byKey(const Key('camera-hold-hint')), findsNothing);

      await tester.tap(find.byKey(const Key('mirror-hold-back')));
      await tester.pumpAndSettle();
      expect(mirror.closes, 1);
    });
  });

  group('OST-074: camera only in these two lessons', () {
    testWidgets('every other lesson stays camera-free, no channel call', (
      tester,
    ) async {
      _tall(tester);
      final calls = _watchChannels();
      final others = [
        for (final l in gtr.lessons)
          if (l.id != _sitting && l.id != _hand) l,
      ];
      expect(others, isNotEmpty);
      for (final l in others.take(12)) {
        await tester.pumpWidget(
          practiceHost(
            V1LessonReaderScreen(
              key: ValueKey(l.id),
              lesson: l,
              checks: _MemoryChecks(),
              cameraLessonsOpen: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('v1-reader-camera')),
          findsNothing,
          reason: l.id,
        );
        expect(
          find.byKey(const Key('v1-reader-mirror')),
          findsNothing,
          reason: l.id,
        );
      }
      expect(calls, isEmpty);
    });
  });

  group('OST-074: code guards', () {
    test('camera module: no network, no storage, no capture-to-file', () {
      final banned = RegExp(
        r'package:http|package:dio|HttpClient|WebSocket|Socket\.connect|'
        r'Supabase|writeAsBytes|writeAsString|openWrite|\.writeAs|'
        r'takePicture|startVideoRecording|startImageStream|'
        r'getTemporaryDirectory|getApplicationDocumentsDirectory|'
        r'SharedPreferences|File\([^)]*\)\.(create|write)',
      );
      for (final f in _cameraModuleFiles()) {
        final src = f.readAsLinesSync().where(
          (l) => !l.trimLeft().startsWith('//'),
        );
        for (final line in src) {
          expect(banned.hasMatch(line), isFalse, reason: '${f.path}: $line');
        }
      }
    });

    test('pose model: its only file write is the model copy, not an image', () {
      final writes = File('lib/app/pose_model.dart')
          .readAsLinesSync()
          .where((l) => RegExp(r'writeAs|openWrite').hasMatch(l))
          .toList();
      expect(writes, hasLength(1));
      expect(writes.single, contains('candidate.writeAsBytes(bytes'));
    });

    test('the live camera practice path is gone', () {
      final lib = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));
      for (final f in lib) {
        final src = f.readAsStringSync();
        expect(
          src.contains('ostinatoCameraPracticeAvailable'),
          isFalse,
          reason: f.path,
        );
        expect(src.contains('live_screen.dart'), isFalse, reason: f.path);
        expect(
          src.contains('setup_check_screen.dart'),
          isFalse,
          reason: f.path,
        );
      }
      expect(File('lib/app/screens/live_screen.dart').existsSync(), isFalse);
      expect(
        File('lib/app/screens/setup_check_screen.dart').existsSync(),
        isFalse,
      );
      // Core is told the coaching camera stays closed.
      final boot = File(
        'lib/app/motion_account_bootstrap.dart',
      ).readAsStringSync();
      expect(boot, contains('cameraCoachingAvailable: false'));
    });
  });
}
