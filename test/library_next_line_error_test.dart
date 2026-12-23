// YENİ-32a: kütüphane kartındaki "sıradaki ders" satırı yüklenemezse hata
// kullanıcıya görünür ve "Yeniden dene" ile yeniden yüklenir.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/screens/library_screen.dart';

const MethodChannel _pathProvider = MethodChannel(
  'plugins.flutter.io/path_provider',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('kart yukleme hatasi gorunur ve yeniden dene calisir', (t) async {
    final repo = (await t.runAsync(ContentRepository.load))!;
    final cue = (await t.runAsync(CueTextResolver.load))!;
    final dir = Directory.systemTemp.createTempSync('yeni32a_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_pathProvider, (call) async => dir.path);
    addTearDown(() {
      debugNextLessonLoader = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_pathProvider, null);
      dir.deleteSync(recursive: true);
    });
    t.view.physicalSize = const Size(390, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final catalog = (await t.runAsync(V1CourseCatalog.load))!;
    final V1Lesson first = V1CourseState(
      catalog,
      <String, V1PracticeRecord>{},
      <String, V1LessonCheck>{},
    ).startNext!.lesson;

    var calls = 0;
    debugNextLessonLoader = (course, accountId) async {
      if (course != 'gtr') return null;
      calls++;
      if (calls == 1) throw StateError('boom');
      return first;
    };

    await t.pumpWidget(
      AccountScope(
        connection: null,
        currentUserId: null,
        child: ContentRepositoryScope(
          repo: repo,
          cueText: cue,
          child: MaterialApp(
            home: LibraryScreen(repo: repo, cueText: cue),
          ),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }

    expect(find.text('Lessons could not be loaded.'), findsOneWidget);
    final retry = find.byKey(const Key('guitar-card-retry'));
    expect(retry, findsOneWidget);
    expect(t.getSize(retry).height, greaterThanOrEqualTo(48));
    expect(calls, 1);

    await t.tap(retry);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }

    expect(calls, 2);
    expect(find.text('Lessons could not be loaded.'), findsNothing);
    expect(retry, findsNothing);
    final line = find.byKey(const Key('guitar-card-measured'));
    expect(
      t.widget<Text>(line).data,
      contains(first.title.of(t.element(line))),
    );
  });
}
