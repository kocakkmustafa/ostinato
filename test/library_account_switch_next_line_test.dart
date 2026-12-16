// YENİ-15: hesap değişiminde kütüphane kartındaki "sıradaki ders" satırı
// (`_MeasuredNextLine`) önceki hesabın ders adını göstermez; yeni hesabın
// yüklemesi bitene dek düz "açık" satırı çizilir.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/screens/library_screen.dart';

const _a = '11111111-1111-4111-8111-111111111111';
const _b = '22222222-2222-4222-8222-222222222222';

const MethodChannel _pathProvider = MethodChannel(
  'plugins.flutter.io/path_provider',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('hesap degisiminde onceki hesabin ders adi gorunmez', (t) async {
    final repo = (await t.runAsync(ContentRepository.load))!;
    final cue = (await t.runAsync(CueTextResolver.load))!;
    final dir = Directory.systemTemp.createTempSync('yeni15_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_pathProvider, (call) async => dir.path);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_pathProvider, null);
      dir.deleteSync(recursive: true);
    });
    t.view.physicalSize = const Size(390, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final catalog = (await t.runAsync(V1CourseCatalog.load))!;
    final first = V1CourseState(
      catalog,
      <String, V1PracticeRecord>{},
      <String, V1LessonCheck>{},
    ).startNext!.lesson;
    // Hesap A ilk dersi bitirmiş: onun sıradaki dersi başkadır.
    await t.runAsync(
      () => V1LessonCheckStore(
        accountUserId: _a,
      ).record(first.id, V1CheckEvidence.selfReport),
    );
    final aChecks = (await t.runAsync(
      () => V1LessonCheckStore(accountUserId: _a).load(),
    ))!;
    final aNext = V1CourseState(
      catalog,
      <String, V1PracticeRecord>{},
      aChecks,
    ).startNext!.lesson;

    Widget host(String id) => AccountScope(
      connection: null,
      currentUserId: id,
      child: ContentRepositoryScope(
        repo: repo,
        cueText: cue,
        child: MaterialApp(
          home: LibraryScreen(repo: repo, cueText: cue),
        ),
      ),
    );
    final line = find.byKey(const Key('guitar-card-measured'));
    String shown() => t.widget<Text>(line).data ?? '';
    Future<void> settle() async {
      for (var i = 0; i < 40; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await t.pump();
      }
    }

    await t.pumpWidget(host(_a));
    await settle();
    final aTitle = aNext.title.of(t.element(line));
    expect(shown(), contains(aTitle), reason: 'A kendi dersini gorur');

    await t.pumpWidget(host(_b));
    await t.pump();
    expect(
      shown(),
      isNot(contains(aTitle)),
      reason: 'B yuklenirken A nin ders adi kalmamali',
    );
    await settle();
    expect(shown(), isNot(contains(aTitle)), reason: 'B kendi dersini gorur');
    expect(shown(), contains(first.title.of(t.element(line))));
  });
}
