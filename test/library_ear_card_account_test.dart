// #378 inceleme notu: kulak (ear) kartı için hata + yeniden dene yolu ve
// hesap değişiminde kart durumunun eski hesaptan bir şey taşımaması.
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
const String _a = '11111111-1111-4111-8111-111111111111';
const String _b = '22222222-2222-4222-8222-222222222222';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ContentRepository repo;
  late CueTextResolver cue;
  late V1Lesson lesson;
  late Directory dir;

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ear_card_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_pathProvider, (call) async => dir.path);
    addTearDown(() {
      debugNextLessonLoader = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_pathProvider, null);
      dir.deleteSync(recursive: true);
    });
  });

  Future<void> load(WidgetTester t) async {
    repo = (await t.runAsync(ContentRepository.load))!;
    cue = (await t.runAsync(CueTextResolver.load))!;
    final catalog = (await t.runAsync(V1CourseCatalog.load))!;
    lesson = V1CourseState(
      catalog,
      <String, V1PracticeRecord>{},
      <String, V1LessonCheck>{},
    ).startNext!.lesson;
    t.view.physicalSize = const Size(390, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Widget app(ValueNotifier<String?> account) => ValueListenableBuilder<String?>(
    valueListenable: account,
    builder: (context, id, _) => AccountScope(
      connection: null,
      currentUserId: id,
      child: ContentRepositoryScope(
        repo: repo,
        cueText: cue,
        child: MaterialApp(
          home: LibraryScreen(repo: repo, cueText: cue),
        ),
      ),
    ),
  );

  testWidgets('kulak karti: hata gorunur, yeniden dene yeniden yukler', (
    t,
  ) async {
    await load(t);
    var calls = 0;
    debugNextLessonLoader = (course, accountId) async {
      if (course != 'ear') return null;
      calls++;
      if (calls == 1) throw StateError('boom');
      return lesson;
    };
    final account = ValueNotifier<String?>(null);
    addTearDown(account.dispose);
    await t.pumpWidget(app(account));
    await settle(t);

    expect(find.byKey(const Key('ear-card-error')), findsOneWidget);
    final retry = find.byKey(const Key('ear-card-retry'));
    expect(retry, findsOneWidget);
    expect(t.getSize(retry).height, greaterThanOrEqualTo(48));
    expect(calls, 1);

    await t.tap(retry);
    await settle(t);

    expect(calls, 2);
    expect(find.byKey(const Key('ear-card-error')), findsNothing);
    expect(retry, findsNothing);
  });

  testWidgets('kulak karti: hesap degisince onceki hesabin hatasi tasinmaz', (
    t,
  ) async {
    await load(t);
    final seen = <String?>[];
    debugNextLessonLoader = (course, accountId) async {
      if (course != 'ear') return null;
      seen.add(accountId);
      if (accountId == _a) throw StateError('boom-a');
      return lesson;
    };
    final account = ValueNotifier<String?>(_a);
    addTearDown(account.dispose);
    await t.pumpWidget(app(account));
    await settle(t);
    expect(find.byKey(const Key('ear-card-error')), findsOneWidget);

    account.value = _b;
    await settle(t);
    expect(seen, contains(_b));
    expect(find.byKey(const Key('ear-card-error')), findsNothing);
    expect(find.byKey(const Key('ear-card-retry')), findsNothing);
    final line = find.byKey(const Key('ear-card-next'));
    expect(
      t.widget<Text>(line).data,
      contains(lesson.title.of(t.element(line))),
    );
  });

  testWidgets('kulak karti: hesap degisince onceki hesabin verisi tasinmaz', (
    t,
  ) async {
    await load(t);
    debugNextLessonLoader = (course, accountId) async {
      if (course != 'ear') return null;
      if (accountId == _a) return lesson;
      throw StateError('boom-b');
    };
    final account = ValueNotifier<String?>(_a);
    addTearDown(account.dispose);
    await t.pumpWidget(app(account));
    await settle(t);
    final next = find.byKey(const Key('ear-card-next'));
    expect(
      t.widget<Text>(next).data,
      contains(lesson.title.of(t.element(next))),
    );
    expect(find.byKey(const Key('ear-card-error')), findsNothing);

    account.value = _b;
    await settle(t);
    expect(find.byKey(const Key('ear-card-error')), findsOneWidget);
    final after = find.byKey(const Key('ear-card-next'));
    expect(
      t.widget<Text>(after).data,
      isNot(contains(lesson.title.of(t.element(after)))),
    );
  });
}
