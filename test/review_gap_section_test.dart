import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/screens/review_screen.dart';

import 'support/closed_instruments_fixture.dart';

/// Review'ın "neyi ölçemedik" bölümü — O-044.
///
/// İki iddiayı kilitler:
///  1. Başlıktaki SAYI listeden TÜRER. Elle yazılıydı ("Three things") ve tam
///     altındaki liste de elle yazılıydı — dördüncü kalem eklenince başlık
///     sessizce bayatlardı. O-029'un ("vitrin korumasızdı") canlı-yüzey hâli.
///  2. Dördüncü kalem ÇALGIYA ÖZEL ve VERİDEN gelir. Üç çalgı üç FARKLI cümle
///     görmeli — aynı cümleyi görüyorlarsa türetim kopmuş, ekran genel bir
///     metne düşmüş demektir.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ContentRepository repo;
  late CueTextResolver cueText;
  setUpAll(() async {
    repo = await ContentRepository.load();
    cueText = await CueTextResolver.load();
  });

  setUp(() {
    final TestWidgetsFlutterBinding b =
        TestWidgetsFlutterBinding.ensureInitialized();
    b.platformDispatcher.views.first.physicalSize = const Size(375, 812);
    b.platformDispatcher.views.first.devicePixelRatio = 1.0;
    addTearDown(b.platformDispatcher.views.first.resetPhysicalSize);
    addTearDown(b.platformDispatcher.views.first.resetDevicePixelRatio);
  });

  Future<List<String>> pumpReview(
    WidgetTester t,
    String id, {
    ContentRepository? from,
  }) async {
    final ContentRepository source = from ?? repo;
    final Discipline d = source.disciplines.firstWhere(
      (Discipline x) => x.id == id,
    );
    await t.pumpWidget(
      ContentRepositoryScope(
        repo: source,
        cueText: cueText,
        child: MaterialApp(
          home: ReviewScreenRoute(
            disciplineId: d.id,
            disciplineName: d.displayName,
            lessonId: d.lessons.first.id,
            lessonName: d.lessons.first.displayName,
            instrumentGap: d.instrumentSpecificGap,
            onDone: () {},
            summary: const SessionSummary(
              elapsedSeconds: 30,
              sampleCount: 100,
              outCount: 10,
            ),
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump();
    expect(t.takeException(), isNull, reason: '$id Review taştı');
    return t
        .widgetList<Text>(find.byType(Text))
        .map((Text w) => w.data ?? '')
        .toList();
  }

  String headline(WidgetTester t) =>
      t.widget<Text>(find.byKey(const Key('review-gap-headline'))).data!;

  // ⚠️ Bu liste ELLE yazılı ve öyle KALMAK ZORUNDA: `testWidgets` KAYIT
  // anında çağrılır, `repo` ise `setUpAll`da yani ÇALIŞTIRMA anında dolar —
  // disiplin döngüsü burada kurulamaz (`real_content_overflow_test.dart`
  // aynı sınırı aynı gerekçeyle taşıyor).
  // Dördüncü çalgı eklenirse bu döngü onu KAPSAMAZ ve test KIRMIZI DA
  // DÖNMEZ — sessizce eksik kalır. O yüzden aşağıdaki "HER canlı çalgıda
  // FARKLI" testi TEST GÖVDESİNDE (repo hazırken) canlı listeyi kendi
  // türetiyor: kapsamın tamamını o kolluyor, bu döngü yalnız başlık-sayı
  // iddiasını üç bilinen çalgıda derinlemesine sınıyor.
  // OST-016 (2.0): library.json carries guitar only (voice and piano left),
  // so this loop is ['guitar'] (it was three; 2 cases fewer). The "every live
  // instrument differs" rule below keeps being exercised with >= 2
  // instruments through a test-only repository.
  for (final String id in const <String>['guitar']) {
    testWidgets('$id — başlıktaki sayı GERÇEK kalem sayısıyla aynı', (
      WidgetTester t,
    ) async {
      final List<String> texts = await pumpReview(t, id);
      final Discipline d = repo.disciplines.firstWhere(
        (Discipline x) => x.id == id,
      );

      // 2 sabit kalem + çalgıya-özel kalem (varsa) — ekranın kendi kuralı
      // (O2-078: kol açısı kalemi, onu gösteren sayfayla birlikte çıktı).
      final int expected = 2 + (d.instrumentSpecificGap.isEmpty ? 0 : 1);
      // 14 dilli katalog (e703632) sayıyı rakamla ve çoğul kuralıyla yazar:
      // "{v0} thing(s), by name." — sayı yine listenin uzunluğundan türer.
      final String noun = expected == 1 ? 'thing' : 'things';
      expect(
        headline(t),
        '$expected $noun, by name.',
        reason: 'başlık listeden TÜREMİYOR — sayı elle yazılmış olabilir',
      );

      // Sayının SAYDIĞI şey gerçekten ekranda mı? Başlık türerken liste boş
      // kalsaydı ikisi de "tutarlı" görünürdü.
      expect(texts, contains(d.instrumentSpecificGap));
    });
  }

  testWidgets('çalgıya-özel kalem HER canlı çalgıda FARKLI', (
    WidgetTester t,
  ) async {
    // ⚠️ SAYI DEĞİL KURAL ölçülüyor (JabLab dersi, koordinatör 2026-08-07:
    // "fazla geniş bir test, ürün doğru genişlerken kırmızıya döner").
    // Önceki hâli `expect(seen.length, 3)` idi ve çalgı listesi de elle
    // yazılıydı — DÖRDÜNCÜ çalgı eklendiği gün bu test, ürün DOĞRU
    // genişlerken kırmızıya dönecekti. Kural şu: kaç canlı çalgı varsa o
    // kadar FARKLI cümle olmalı; sayı listeden türer.
    // OST-016: the shipped library has ONE live instrument, so the rule is
    // exercised on a test-only repository with three (guitar + two closed
    // ones); the shipped set itself is pinned by the next test.
    final ContentRepository many = (await t.runAsync(
      loadRepoWithClosedInstruments,
    ))!;
    final List<Discipline> live = many.disciplines
        .where((Discipline d) => d.status == 'live')
        .toList();
    final Set<String> seen = <String>{};
    for (final Discipline d in live) {
      await pumpReview(t, d.id, from: many);
      seen.add(d.instrumentSpecificGap);
    }
    expect(
      seen.length,
      live.length,
      reason:
          'çalgıya-özel kalem çalgıya göre DEĞİŞMİYOR — türetim kopmuş '
          've ekran genel bir metne düşmüş olabilir',
    );
    expect(seen.any((String s) => s.isEmpty), isFalse);
    expect(
      live.length,
      greaterThan(1),
      reason: 'tek çalgıyla "her çalgıda farklı" iddiası vakum-doğru olur',
    );
  });

  test('gönderilen kütüphanede canlı çalgılar tam olarak {guitar}', () {
    // OST-016: açık eşitlik. Bir çalgı eklenirse/çıkarsa bu test KIRMIZI döner
    // ve yukarıdaki döngü (['guitar']) ile birlikte güncellenmek zorunda.
    expect(
      repo.disciplines
          .where((Discipline d) => d.status == 'live')
          .map((Discipline d) => d.id)
          .toSet(),
      <String>{'guitar'},
    );
  });

  test('her canlı disiplin çalgıya-özel boşluğunu ve KAYNAĞINI taşır', () {
    for (final Discipline d in repo.disciplines.where(
      (Discipline x) => x.status == 'live',
    )) {
      expect(
        d.instrumentSpecificGap,
        isNotEmpty,
        reason:
            '${d.id}: Review 4. kalemi boş — ekran sessizce 3 kaleme '
            'düşer ve başlık da onunla birlikte küçülür, yani kayıp '
            'GÖRÜNMEZ olur',
      );
      expect(
        d.instrumentSpecificGap.length,
        greaterThan(60),
        reason: '${d.id}: yer-tutucu görünüyor (kural 10 ile aynı ruh)',
      );
    }
  });
}
