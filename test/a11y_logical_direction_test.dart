// YENİ-31: mantıksal yön kapısı. `lib/` içinde fiziksel sol/sağ kullanımı ve
// doğrudan `fontSize:` ile verilen 12 sp altı sabit yazı boyutu 0 olmalı
// (`monoText/hankenText(size:)` yardımcıları ayrı tavanla sayılır); gerçekten fiziksel olan satır
// (ölçek/zaman ekseni gibi) satır sonunda `fiziksel-yön:` yorumu taşır,
// porteye göre ölçeklenen glif `boyut-yok:` yorumu taşır. Kapıyı yalnız
// sıkılaştırın: izin satırı eklemek gerekçe ister.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/drill/drill_screen.dart';
import 'package:ostinato/app/tuner/tuner_controller.dart';
import 'package:ostinato/app/tuner/tuner_screen.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import 'support/practice_host.dart';

final _physicalAlignment = RegExp(
  r'(?<![A-Za-z])Alignment\.(top|center|bottom)(Left|Right)\b',
);
final _onlySide = RegExp(r'EdgeInsets\.only\([^)]*\b(left|right)\s*:');
final _textAlign = RegExp(r'TextAlign\.(left|right)\b');
final _fromLtrb = RegExp(r'EdgeInsets\.fromLTRB\(\s*([^,]+),[^,]+,\s*([^,]+),');
final _smallFont = RegExp(r'fontSize:\s*([0-9]|1[01])(\.[0-9]+)?\b');
final _physicalAlignmentCtor = RegExp(r'(?<![A-Za-z])Alignment\(');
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
          (_physicalAlignmentCtor.hasMatch(l) ||
              _physicalAlignment.hasMatch(l) ||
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

/// Yardımcı çağrılarında (`monoText`, `hankenText`) 12 sp altı boyut sayısı.
/// `size:` verilmeyen `monoText()` varsayılanı 12'dir (sayılmaz). TAVAN 0:
/// 12 sp altı yardımcı boyut yoktur; artması kırmızı.
const int _helperSmallSizeCeiling = 0;

int _helperSmallSizeCount() {
  final call = RegExp(r'\b(monoText|hankenText)\(');
  final size = RegExp(r'\bsize:\s*([0-9]+(?:\.[0-9]+)?)');
  var n = 0;
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'));
  for (final f in files) {
    if (f.path.endsWith('ostinato_theme.dart')) continue; // tanımlar
    final src = f.readAsStringSync();
    for (final m in call.allMatches(src)) {
      var depth = 1;
      var i = m.end;
      while (i < src.length && depth > 0) {
        final c = src[i];
        if (c == '(') depth++;
        if (c == ')') depth--;
        i++;
      }
      final args = src.substring(m.end, i - 1);
      final sz = size.firstMatch(args);
      if (sz != null && double.parse(sz.group(1)!) < 12) n++;
    }
  }
  return n;
}

void main() {
  test('lib/ has no physical direction and no direct fixed font < 12 sp', () {
    expect(_scan(), isEmpty);
  });

  test('helper-sized text below 12 sp never grows past the ceiling', () {
    expect(_helperSmallSizeCount(), lessThanOrEqualTo(_helperSmallSizeCeiling));
  });

  test('helper default sizes are at least 12 sp', () {
    // `size:` verilmeyen çağrılar varsayılanı kullanır; varsayılan 12 altına
    // inerse statik tarama bunu görmez, bu iddia yakalar.
    expect(monoText().fontSize, greaterThanOrEqualTo(12));
    expect(hankenText().fontSize, greaterThanOrEqualTo(12));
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
    final box = tester.getRect(option);
    final text = find.descendant(of: option, matching: find.byType(RichText));
    final para = tester.renderObject<RenderParagraph>(text.first);
    final glyphs = para.getBoxesForSelection(
      TextSelection(
        baseOffset: 0,
        extentOffset: para.text.toPlainText().length,
      ),
    );
    final topLeft = para.localToGlobal(Offset.zero);
    final left =
        topLeft.dx + glyphs.map((b) => b.left).reduce((a, b) => a < b ? a : b);
    final right =
        topLeft.dx + glyphs.map((b) => b.right).reduce((a, b) => a > b ? a : b);
    // RTL: the text hugs the right (start) edge, far from the left edge.
    expect(box.right - right, lessThan(left - box.left));
  });
}
