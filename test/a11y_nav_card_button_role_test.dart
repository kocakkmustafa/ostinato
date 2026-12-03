import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/design/widgets.dart' show NavCardInkWell;
import 'package:ostinato/app/screens/course_screen.dart';
import 'package:ostinato/app/screens/instrument_screen.dart';
import 'package:ostinato/app/screens/library_screen.dart';

/// OST-100 (DEN-AE-13): ana gezinme `InkWell` kartları ekran okuyucuya
/// "düğme" olarak görünür. `InkWell` kendi başına `button` bayrağı koymaz;
/// kart `Semantics(button: true)` ile sarılı olmalı. Test, her ekrandaki
/// dokunulabilir `InkWell` için birleşik anlam düğümünün `isButton` bayrağını
/// ve bir etiketi olduğunu sınar (etiketsiz düğme okunmaz).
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
    binding.platformDispatcher.views.first.physicalSize = const Size(390, 844);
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

  /// Ekrandaki dokunulabilir her `InkWell` düğme rolünde ve etiketli olmalı.
  void expectEveryInkWellIsLabeledButton(WidgetTester t, String screen) {
    final inkWells = find
        .byType(InkWell)
        .evaluate()
        .map((e) => e.widget as InkWell)
        .where((w) => w.onTap != null)
        .length;
    expect(inkWells, greaterThan(0), reason: '$screen: kart bulunamadı');
    final targets = find.byWidgetPredicate(
      (w) => w is InkWell && w.onTap != null,
    );
    for (final e in targets.evaluate()) {
      final node = t.getSemantics(find.byElementPredicate((x) => x == e));
      // ignore: deprecated_member_use
      final isButton = node.hasFlag(SemanticsFlag.isButton);
      expect(isButton, isTrue, reason: '$screen: InkWell kartı button değil');
      expect(
        node.label.trim(),
        isNotEmpty,
        reason: '$screen: InkWell kartı etiketsiz',
      );
    }
  }

  testWidgets('Kütüphane: gezinme kartları button + etiketli', (t) async {
    final handle = t.ensureSemantics();
    await pump(t, LibraryScreen(repo: repo, cueText: cueText));
    // Kartlar gerçekten var: çalgı kartı, kulak eğitimi, başlangıç satırı.
    expect(find.byKey(const Key('ear-training-entry')), findsOneWidget);
    expect(find.byKey(const Key('starter-guitar')), findsOneWidget);
    expect(
      find.byType(NavCardInkWell),
      findsAtLeastNWidgets(3),
      reason: 'kütüphane: 3 gezinme kartı',
    );
    expectEveryInkWellIsLabeledButton(t, 'Library');
    handle.dispose();
  });

  testWidgets('Çalgı sayfası: kurs kartı button + etiketli', (t) async {
    final handle = t.ensureSemantics();
    final d = repo.disciplines.firstWhere((x) => x.id == 'guitar');
    await pump(t, InstrumentScreenRoute(discipline: d));
    expect(find.byType(NavCardInkWell), findsWidgets, reason: 'kurs kartı');
    expectEveryInkWellIsLabeledButton(t, 'Instrument');
    handle.dispose();
  });

  testWidgets('Kurs sayfası: ders satırı button + etiketli', (t) async {
    final handle = t.ensureSemantics();
    final d = repo.disciplines.firstWhere((x) => x.id == 'guitar');
    await pump(t, CourseScreenRoute(discipline: d, course: d.courses.first));
    expect(find.byType(NavCardInkWell), findsWidgets, reason: 'ders satırları');
    expectEveryInkWellIsLabeledButton(t, 'Course');
    handle.dispose();
  });
}
