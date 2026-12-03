import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/design/widgets.dart' show NavCardInkWell;
import 'package:ostinato/app/screens/course_screen.dart';
import 'package:ostinato/app/screens/instrument_screen.dart';
import 'package:ostinato/app/screens/library_screen.dart';

/// OST-098 D1 (DEN-AE-14): harici klavyeyle (Tab / Shift+Tab / Enter / Space)
/// ders listesi katmanında (kitaplık, çalgı, kurs ekranı) her etkileşimli öğeye
/// ULAŞILIR, sıra okuma sırasıdır (yukarıdan aşağı, aynı satırda baştan sona) ve
/// odaktaki karta Enter/Space dokunuşla aynı eylemi yapar.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ContentRepository repo;
  late CueTextResolver cueText;
  setUpAll(() async {
    repo = await ContentRepository.load();
    cueText = await CueTextResolver.load();
  });

  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    // Uzun yüzey: kaydırma odak koordinatlarını oynatmasın.
    binding.platformDispatcher.views.first.physicalSize = const Size(390, 2400);
    binding.platformDispatcher.views.first.devicePixelRatio = 1.0;
    addTearDown(binding.platformDispatcher.views.first.resetPhysicalSize);
    addTearDown(binding.platformDispatcher.views.first.resetDevicePixelRatio);
  });

  Future<void> pump(WidgetTester t, Widget screen) async {
    await t.pumpWidget(
      ContentRepositoryScope(
        repo: repo,
        cueText: cueText,
        child: MaterialApp(home: screen),
      ),
    );
    await t.pump();
    await t.pump();
  }

  /// Tab ile baştan sona dolaşır; başa dönünce durur. Her durağın dikdörtgeni.
  Future<List<Rect>> tabStops(WidgetTester t, {int max = 60}) async {
    final stops = <Rect>[];
    for (var i = 0; i < max; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      final r = FocusManager.instance.primaryFocus?.rect;
      if (r == null) break;
      if (stops.isNotEmpty && r == stops.first) break;
      stops.add(r);
    }
    return stops;
  }

  void expectReachAndOrder(WidgetTester t, List<Rect> stops, String screen) {
    expect(stops, isNotEmpty, reason: '$screen: Tab hiçbir öğeye ulaşmadı');
    // Ulaşım: ekrandaki her dokunulabilir `InkWell` bir durağın içinde.
    final tappable = find.byWidgetPredicate(
      (w) => w is InkWell && w.onTap != null,
    );
    expect(tappable, findsWidgets, reason: '$screen: etkileşimli öğe yok');
    for (final e in tappable.evaluate()) {
      final box = t.getRect(find.byElementPredicate((x) => x == e));
      final reached = stops.any((s) => box.inflate(1).contains(s.center));
      expect(
        reached,
        isTrue,
        reason: '$screen: Tab ${box.toString()} öğesine ulaşmıyor',
      );
    }
    // Sıra: okuma sırası (üst kenar azalmaz; aynı satırda sol kenar artar).
    for (var i = 1; i < stops.length; i++) {
      final a = stops[i - 1];
      final b = stops[i];
      final sameRow = (b.top - a.top).abs() < 1;
      expect(
        b.top >= a.top - 1 && (!sameRow || b.left >= a.left - 1),
        isTrue,
        reason: '$screen: ${i - 1}→$i okuma sırası bozuk ($a → $b)',
      );
    }
  }

  testWidgets('Kitaplık: Tab her etkileşimli öğeye okuma sırasıyla ulaşır', (
    t,
  ) async {
    await pump(t, LibraryScreen(repo: repo, cueText: cueText));
    expectReachAndOrder(t, await tabStops(t), 'Kitaplık');
  });

  testWidgets(
    'Çalgı sayfası: Tab her etkileşimli öğeye okuma sırasıyla ulaşır',
    (t) async {
      final d = repo.disciplines.firstWhere((x) => x.id == 'guitar');
      await pump(t, InstrumentScreenRoute(discipline: d));
      expectReachAndOrder(t, await tabStops(t), 'Çalgı');
    },
  );

  testWidgets(
    'Kurs sayfası: Tab her etkileşimli öğeye okuma sırasıyla ulaşır',
    (t) async {
      final d = repo.disciplines.firstWhere((x) => x.id == 'guitar');
      await pump(t, CourseScreenRoute(discipline: d, course: d.courses.first));
      expectReachAndOrder(t, await tabStops(t), 'Kurs');
    },
  );

  // SABOTAJ KANITI: kilit testinin gerçekten koruduğunu gösterir. Bellekte
  // (test-içi) iki bozuk ekran: okuma sırasını tersine çeviren sayısal odak
  // sırası ve odak alamayan (canRequestFocus:false) kart. Yardımcı denetim
  // ikisinde de KIRMIZI vermeli (TestFailure fırlatır).
  Widget card(Key k, {bool focusable = true}) => Material(
    child: InkWell(
      key: k,
      canRequestFocus: focusable,
      onTap: () {},
      child: const SizedBox(height: 48, width: 200, child: Text('Kart')),
    ),
  );

  testWidgets('sabotaj: okuma sırasını bozan düzen KIRMIZI verir', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FocusTraversalGroup(
            policy: OrderedTraversalPolicy(),
            child: Column(
              children: <Widget>[
                FocusTraversalOrder(
                  order: const NumericFocusOrder(2),
                  child: card(const Key('ust')),
                ),
                FocusTraversalOrder(
                  order: const NumericFocusOrder(1),
                  child: card(const Key('alt')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final stops = await tabStops(t);
    expect(stops, hasLength(2));
    expect(
      () => expectReachAndOrder(t, stops, 'sabotaj-sıra'),
      throwsA(
        isA<TestFailure>().having(
          (e) => e.message,
          'message',
          contains('okuma sırası bozuk'),
        ),
      ),
      reason: 'ters odak sırası okuma sırası denetiminden kaçmamalı',
    );
  });

  testWidgets('sabotaj: odak alamayan kart (ulaşılamaz) KIRMIZI verir', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: <Widget>[
              card(const Key('a')),
              card(const Key('b'), focusable: false),
            ],
          ),
        ),
      ),
    );
    final stops = await tabStops(t);
    expect(stops, hasLength(1), reason: 'yalnız odak alabilen kart durak olur');
    expect(
      () => expectReachAndOrder(t, stops, 'sabotaj-ulaşım'),
      throwsA(
        isA<TestFailure>().having(
          (e) => e.message,
          'message',
          contains('ulaşmıyor'),
        ),
      ),
      reason: 'ulaşılamayan etkileşimli öğe ulaşım denetiminden kaçmamalı',
    );
  });

  testWidgets('Odaktaki gezinme kartı Enter ve Space ile etkinleşir', (
    t,
  ) async {
    var taps = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Material(
            child: NavCardInkWell(
              onTap: () => taps++,
              child: const SizedBox(height: 48, child: Text('Kart')),
            ),
          ),
        ),
      ),
    );
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(taps, 1, reason: 'Enter kartı etkinleştirmeli');
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    await t.pump();
    expect(taps, 2, reason: 'Space kartı etkinleştirmeli');
  });
}
