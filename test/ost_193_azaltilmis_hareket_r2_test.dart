// OST-193 (yol: "OST-101 dışı sahne ve alıştırma ekranları; kabul: test"):
// sahne, alıştırma (drill), pratik ve akort ekranlarında kendi hareket
// kurgusu yok ya da hareket tercihine bağlı. Mevcut testleri tamamlar
// (yalnız ekleme).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/drill_generator.dart';
import 'package:ostinato/app/drill/drill_screen.dart';

import 'support/practice_host.dart';

const _sceneDirs = [
  'lib/app/stage',
  'lib/app/drill',
  'lib/app/practice',
  'lib/app/tuner',
  'lib/app/first_minutes',
  'lib/app/test_flow',
];

// Sahne ve alıştırma ekranlarında kendi animasyonu olmamalı; tek istisna
// OST-101'de ele alınan, hareket tercihine bağlı metronom noktası. Ayrıca
// alıştırma listesindeki birim oku (_UnitTile) süresini motionDuration'dan
// alır; hareket azaltılınca Duration.zero olur.
const _allowed = {
  'lib/app/practice/loop/metronome_beat_view.dart',
  'lib/app/practice/loop/v1_practice_list_screen.dart',
};

final _motion = RegExp(
  r'Animated[A-Z]\w*\(|TweenAnimationBuilder|AnimationController|'
  r'\banimateTo\(|\banimateToPage\(|\bHero\(|\bFadeTransition\(|'
  r'\bSlideTransition\(|\bScaleTransition\(|\bPageView\(|'
  r'\bPageRouteBuilder\(|\btransitionDuration\b|\bBackdropFilter\(',
);

Iterable<File> _files() => [
  for (final d in _sceneDirs)
    ...Directory(d)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart')),
];

String _code(File f) =>
    f.readAsLinesSync().where((l) => !l.trimLeft().startsWith('//')).join('\n');

void main() {
  test('kaynak: sahne ve alıştırma ekranlarında korumasız animasyon yok', () {
    final offenders = <String>[];
    for (final f in _files()) {
      if (_allowed.contains(f.path)) continue;
      if (_motion.hasMatch(_code(f))) offenders.add(f.path);
    }
    expect(offenders, isEmpty);
  });

  test('kaynak: istisna dosya hareket tercihini okur', () {
    for (final p in _allowed) {
      expect(
        File(p).readAsStringSync(),
        contains('motionDuration('),
        reason: p,
      );
    }
  });

  // İstisna dosya bütünüyle muaf değildir: içindeki her hareket kurgusunun
  // bir motionDuration çağrısı olmalı. İstisna dosyaya korumasız yeni bir
  // animasyon eklenirse bu test kırmızı olur (#410 sonrası daraltma).
  test('kaynak: istisna dosyada her hareket motionDuration ile korunur', () {
    for (final p in _allowed) {
      final code = _code(File(p));
      final motions = _motion.allMatches(code).length;
      final guards = 'motionDuration('.allMatches(code).length;
      expect(motions, greaterThan(0), reason: '$p: istisna artık gereksiz');
      expect(
        guards,
        greaterThanOrEqualTo(motions),
        reason: '$p: $motions hareket, $guards koruma',
      );
    }
  });

  test('kaynak: ensureVisible süresiz çağrılır (anında kaydırma)', () {
    for (final f in _files()) {
      final code = _code(f);
      for (final m in RegExp(r'ensureVisible\(([^;]*)\);').allMatches(code)) {
        expect(
          m.group(1),
          isNot(contains('duration')),
          reason: '${f.path}: süreli kaydırma',
        );
      }
    }
  });

  testWidgets('drill: disableAnimations açıkken yanıt sonrası kare kalmaz', (
    t,
  ) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    t.view.physicalSize = const Size(900, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final drill = V1Lesson.fromJson(
      jsonDecode(File('content/v1/gtr/gtr-s2-m09-02.json').readAsStringSync()),
    ).practice.drill!;
    final qs = generateDrill(drill, seed: 11);
    await t.pumpWidget(
      practiceHost(DrillScreen(drill: drill, title: 'Drill', seed: 11)),
    );
    await t.pump();
    await t.tap(find.byKey(Key('drill-option-${qs[0].answer}')));
    await t.pump();
    // Tek karede son durum: geri bildirim görünür, başka kare istenmez.
    expect(find.byKey(const Key('drill-feedback')), findsOneWidget);
    // Ekranın kendi hareket widget'ı yok (Material mürekkep efekti ayrı).
    expect(find.byType(AnimatedContainer), findsNothing);
    expect(find.byType(AnimatedSwitcher), findsNothing);
    expect(find.byType(AnimatedOpacity), findsNothing);
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
  });
}
