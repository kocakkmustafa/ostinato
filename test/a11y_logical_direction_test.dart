// YENİ-31: mantıksal yön kapısı. `lib/` içinde fiziksel sol/sağ kullanımı ve
// 12 sp altı sabit yazı boyutu 0 olmalı; gerçekten fiziksel olan satır
// (ölçek/zaman ekseni gibi) satır sonunda `fiziksel-yön:` yorumu taşır,
// porteye göre ölçeklenen glif `boyut-yok:` yorumu taşır. Kapıyı yalnız
// sıkılaştırın: izin satırı eklemek gerekçe ister.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/drill/drill_screen.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/tuner/tuner_controller.dart';
import 'package:ostinato/app/tuner/tuner_screen.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'dart:convert';

import 'support/practice_host.dart';

final _physicalAlignment = RegExp(
  r'(?<![A-Za-z])Alignment\.(top|center|bottom)(Left|Right)\b',
);
final _onlySide = RegExp(r'EdgeInsets\.only\([^)]*\b(left|right)\s*:');
final _textAlign = RegExp(r'TextAlign\.(left|right)\b');
final _fromLtrb = RegExp(r'EdgeInsets\.fromLTRB\(\s*([^,]+),[^,]+,\s*([^,]+),');
final _smallFont = RegExp(r'fontSize:\s*([0-9]|1[01])(\.[0-9]+)?\b');
final _sideLine = RegExp(r'^\s*(left|right)\s*:');

List<String> _scan() {
  final bad = <String>[];
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'));
  for (final f in files) {
    final lines = f.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      final where = '${f.path}:${i + 1}';
      final physicalOk = l.contains('fiziksel-yön:');
      if (!physicalOk &&
          (_physicalAlignment.hasMatch(l) ||
              _onlySide.hasMatch(l) ||
              _textAlign.hasMatch(l))) {
        bad.add('$where fiziksel yön: ${l.trim()}');
      }
      final m = _fromLtrb.firstMatch(l);
      if (!physicalOk &&
          m != null &&
          m.group(1)!.trim() != m.group(2)!.trim()) {
        bad.add('$where asimetrik fromLTRB: ${l.trim()}');
      }
      if (!l.contains('boyut-yok:') && _smallFont.hasMatch(l)) {
        bad.add('$where 12 sp altı yazı: ${l.trim()}');
      }
      if (RegExp(r'(?<![A-Za-z])Positioned\($').hasMatch(l.trimRight()) ||
          RegExp(r'(?<![A-Za-z])Positioned\(').hasMatch(l)) {
        for (var j = i; j < lines.length && j < i + 6; j++) {
          if (_sideLine.hasMatch(lines[j]) &&
              !lines[j].contains('fiziksel-yön:') &&
              !lines[j - 1].contains('fiziksel-yön:')) {
            bad.add(
              '${f.path}:${j + 1} Positioned left/right: '
              '${lines[j].trim()}',
            );
          }
        }
      }
    }
  }
  return bad;
}

void main() {
  test('lib/ has no physical direction and no fixed font below 12 sp', () {
    expect(_scan(), isEmpty);
  });

  testWidgets('tuner: the trace kicker starts at the start edge in RTL', (
    tester,
  ) async {
    final source = FakeAudioSource();
    final controller = TunerController(source: source);
    addTearDown(() async {
      controller.dispose();
      await source.dispose();
    });
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final dir in [TextDirection.rtl, TextDirection.ltr]) {
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(dir == TextDirection.rtl ? 'ar' : 'en'),
          builder: (c, child) =>
              Directionality(textDirection: dir, child: child!),
          home: TunerScreen(controller: controller),
        ),
      );
      final align = find.byWidgetPredicate(
        (w) => w is Align && w.alignment == AlignmentDirectional.centerStart,
      );
      expect(align, findsOneWidget);
      final box = tester.getRect(align);
      final child = tester.getRect(
        find.descendant(of: align, matching: find.byType(Text)).first,
      );
      if (dir == TextDirection.rtl) {
        expect(child.right, closeTo(box.right, 0.5));
      } else {
        expect(child.left, closeTo(box.left, 0.5));
      }
    }
  });

  testWidgets('drill: answer options align to the start edge in RTL', (
    tester,
  ) async {
    final drill = V1Lesson.fromJson(
      jsonDecode(File('content/v1/gtr/gtr-s2-m09-02.json').readAsStringSync()),
    ).practice.drill!;
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      practiceHost(
        Directionality(
          textDirection: TextDirection.rtl,
          child: DrillScreen(drill: drill, title: 'Drill', seed: 11),
        ),
        locale: 'ar',
      ),
    );
    await tester.pumpAndSettle();
    final option = find.byKey(const Key('drill-option-0'));
    final align = find.descendant(
      of: option,
      matching: find.byWidgetPredicate(
        (w) => w is Align && w.alignment is AlignmentDirectional,
      ),
    );
    expect(align, findsWidgets);
    final a = tester.widget<Align>(align.first);
    // Start edge in RTL is the right edge.
    expect(
      a.alignment.resolve(Directionality.of(tester.element(align.first))).x,
      1,
    );
  });
}
