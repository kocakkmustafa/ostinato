// YENİ-20: ilk açılıştan ilk ÖLÇÜLÜ (mikrofonla dinlenen) dersin başlamasına
// kadar uygulama içi dokunuş ≤ 5. Yol satırı: "karşılama tek ekran, çalgı,
// ilk ders; kurulum adımları ders içinde; mikrofon izni ilk dinlemede".
//
// Taze kurulum, yalnız gerçek düğmelere basan sayaçlı `tap()`; sistem izin
// penceresi uygulama dokunuşu sayılmaz (kapı sahte: istek sayılır).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/screens/library_screen.dart';
import 'package:ostinato/main.dart';
import 'package:permission_handler/permission_handler.dart';

const MethodChannel _pathProvider = MethodChannel(
  'plugins.flutter.io/path_provider',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('taze kurulum: ilk ölçülü dersin Başlat düğmesine ≤5 dokunuş', (
    WidgetTester t,
  ) async {
    final repo = (await t.runAsync(ContentRepository.load))!;
    final cue = (await t.runAsync(CueTextResolver.load))!;
    final dir = Directory.systemTemp.createTempSync('yeni20_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_pathProvider, (call) async => dir.path);
    MicPermissionGate.resetForTest();
    int micRequests = 0;
    MicPermissionGate.status = () async => PermissionStatus.denied;
    MicPermissionGate.request = () async {
      micRequests++;
      return PermissionStatus.denied;
    };
    addTearDown(() {
      MicPermissionGate.resetForTest();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_pathProvider, null);
      dir.deleteSync(recursive: true);
    });
    t.view.physicalSize = const Size(390, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    int taps = 0;
    final List<String> log = <String>[];
    Future<void> settle() async {
      for (var i = 0; i < 30; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(Finder f, String what) async {
      expect(f, findsWidgets, reason: '"$what" ekranda yok');
      await t.ensureVisible(f.first);
      await t.tap(f.first);
      taps++;
      log.add('$taps. $what');
      await settle();
    }

    await t.pumpWidget(
      ContentRepositoryScope(
        repo: repo,
        cueText: cue,
        child: AccountScope(
          connection: null,
          currentUserId: null,
          child: MaterialApp(
            home: OstinatoHome(
              repo: repo,
              cueText: cue,
              store: InMemoryOnboardingStore(),
              alreadyOnboarded: false,
            ),
          ),
        ),
      ),
    );
    await settle();

    final List<String> ticked = <String>[];
    // Yürüyüş: ekrandaki bilinen gerçek düğmeye bas; Başlat görününce dur.
    Map<String, Finder> rulesNow() => <String, Finder>{
      'karşılama': find.byKey(const Key('onboarding-primary')),
      'çalgı: Guitar': find.descendant(
        of: find.byType(LibraryScreen),
        matching: find.text('Guitar'),
      ),
      'sıradaki dersi başlat': find.byKey(
        const Key('guitar-measured-practice-entry'),
      ),
      'okuma: onay kutusu': find.byKey(Key('v1-reader-check-${ticked.length}')),
      'okuma: bitti': find.byKey(const Key('v1-reader-mark-done')),
      'okuma: sıradaki': find.byKey(const Key('v1-reader-next')),
      'kurulum: atla': find.byKey(const Key('setup-skip')),
      'kurulum: özet': find.byKey(const Key('setup-primary')),
    };
    while (find.byKey(const Key('practice-start')).evaluate().isEmpty) {
      String? hit;
      final Map<String, Finder> rules = rulesNow();
      for (final MapEntry<String, Finder> r in rules.entries) {
        if (r.value.evaluate().isNotEmpty) {
          hit = r.key;
          break;
        }
      }
      if (hit == null || taps > 40) {
        // ignore: avoid_print
        print('TAKILDI sayı=$taps log=$log');
        final texts = t
            .widgetList<Text>(find.byType(Text))
            .map((x) => x.data)
            .whereType<String>()
            .take(25);
        // ignore: avoid_print
        print('ekran metinleri: $texts');
        fail('Başlat düğmesine varılamadı (takıldı) · $taps dokunuş');
      }
      // Onay kutuları sayfa değişince sıfırlanır: işaret listesi yalnız
      // okuma ekranında anlamlı.
      if (hit == 'okuma: onay kutusu') {
        ticked.add(hit);
      } else if (hit != 'okuma: bitti') {
        ticked.clear();
      }
      await tap(rules[hit]!, hit);
    }

    final PracticeLoopScreen screen = t.widget<PracticeLoopScreen>(
      find.byType(PracticeLoopScreen),
    );
    expect(screen.lesson.practice.sequence, isNotNull, reason: 'ölçülü ders');
    await tap(find.byKey(const Key('practice-start')), 'Başlat');
    // ignore: avoid_print
    print('DOKUNUŞ SAYISI: $taps · $log · ders ${screen.lesson.id}');
    expect(micRequests, greaterThan(0), reason: 'izin ilk dinlemede istenmeli');
    expect(taps, lessThanOrEqualTo(5));
  });
}
