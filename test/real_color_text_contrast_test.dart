// OST-192: Flutter'ın `textContrastGuideline` piksel örnekleyicisi gradyan/cam
// zeminde küçük metinde yanlış alarm veriyor (iki "mod" da zemin tonu → 1,12).
// `RealColorTextContrastGuideline`: ön plan = çizilen metnin GERÇEK rengi
// (alfa zemin üstüne bileşik), zemin = metin kutusunun 4 px'lik HALKASI (glif
// içermez; gradyan/cam bileşik gerçek piksel), oran = halkadaki EN KÖTÜ örnek.
// Çözümlenemeyen metin (karışık renkli `Text.rich`, renksiz stil) → null
// (fail-closed: karar Flutter'ın örnekleyicisine kalır, yardımcı "geçti"
// diyemez). Kapı gevşemez: eşik Flutter'la aynı (4,5; büyük metinde 3,0).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/real_color_text_contrast.dart';

const Color _darkEnd = Color(0xFF14102A);
const Color _lightEnd = Color(0xFF5A4FA0);

Future<void> _pump(
  WidgetTester t, {
  required Widget text,
  Gradient? gradient,
  Color flat = const Color(0xFF14102A),
}) async {
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        backgroundColor: flat,
        body: Center(
          child: Container(
            key: const Key('zemin'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(gradient: gradient),
            child: text,
          ),
        ),
      ),
    ),
  );
}

double _ratio(Color a, Color b) {
  final double l1 = a.computeLuminance();
  final double l2 = b.computeLuminance();
  final double hi = l1 > l2 ? l1 : l2;
  final double lo = l1 > l2 ? l2 : l1;
  return (hi + .05) / (lo + .05);
}

const LinearGradient _wide = LinearGradient(
  colors: <Color>[_darkEnd, _lightEnd],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('gradyan zeminde yüksek kontrast: gerçek oran aralıkta, GEÇER', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    const Color fg = Color(0xFFEDE9FA);
    await _pump(
      t,
      gradient: _wide,
      text: const Text('DİL', style: TextStyle(fontSize: 9.5, color: fg)),
    );
    final double? worst = await RealColorTextContrastGuideline.worstRatio(
      t,
      find.text('DİL'),
    );
    expect(worst, isNotNull, reason: 'düz renkli Text çözümlenmeli');
    // Beklenen: koddaki renklerden bağımsız hesap; halka gradyanın bir
    // dilimini örnekler → iki uç oranının arasında (±0,15).
    final double atDark = _ratio(fg, _darkEnd);
    final double atLight = _ratio(fg, _lightEnd);
    expect(worst!, greaterThanOrEqualTo(atLight - .15));
    expect(worst, lessThanOrEqualTo(atDark + .15));
    await expectLater(
      t,
      meetsGuideline(const RealColorTextContrastGuideline()),
    );
    handle.dispose();
  });

  // --- Yöntem değişikliği (kenar-medyanı) denetimleri (Yönetim şartı) ---------
  // Halka 4 kenara bölünür (kenar başına en fazla 3 px derinlik); kenarın
  // MEDYANI alınır, 4 kenarın EN KÖTÜSÜ kararı verir. Tek piksel/çizgi uç
  // değeri (komşu kenarlık) medyanı bozmaz; kenarın TAMAMI düşük karşıtlık
  // olursa medyan da düşer (gerçek sorun gizlenmez).
  const Color neighbour = Color(0xFFBEBDC0);

  Widget row(Widget beside) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      const Text(
        'DIL',
        style: TextStyle(fontSize: 16, color: Color(0xFFEDE9FA)),
      ),
      beside,
    ],
  );

  testWidgets('(i) yanda 1 px açık çizgi: kenar-medyanı dışlar, GEÇER', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    await _pump(
      t,
      flat: _darkEnd,
      text: row(
        const Row(
          children: <Widget>[
            SizedBox(width: 1),
            // Metin kutusunun 2 px sağında 1 px'lik çizgi (komşu kenarlık).
            SizedBox(width: 1),
            SizedBox(width: 1, height: 40, child: ColoredBox(color: neighbour)),
          ],
        ),
      ),
    );
    final double? worst = await RealColorTextContrastGuideline.worstRatio(
      t,
      find.text('DIL'),
    );
    expect(worst, isNotNull);
    expect(worst!, greaterThanOrEqualTo(4.5), reason: 'tek çizgi zemin değil');
    await expectLater(
      t,
      meetsGuideline(const RealColorTextContrastGuideline()),
    );
    handle.dispose();
  });

  testWidgets('(ii) bir kenarın TAMAMI açık gri: KIRMIZI kalır', (t) async {
    final handle = t.ensureSemantics();
    await _pump(
      t,
      flat: _darkEnd,
      text: row(
        const Row(
          children: <Widget>[
            SizedBox(width: 1),
            SizedBox(width: 8, height: 40, child: ColoredBox(color: neighbour)),
          ],
        ),
      ),
    );
    final double? worst = await RealColorTextContrastGuideline.worstRatio(
      t,
      find.text('DIL'),
    );
    expect(worst, isNotNull);
    expect(worst!, lessThan(4.5), reason: 'kenarın tamamı düşük karşıtlık');
    await expectLater(
      t,
      doesNotMeetGuideline(const RealColorTextContrastGuideline()),
    );
    handle.dispose();
  });

  testWidgets('gradyan: eski (piksel-en-kötü) ve yeni (kenar-medyanı) yan yana', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    await _pump(
      t,
      gradient: _wide,
      text: const Text(
        'DIL',
        style: TextStyle(fontSize: 9.5, color: Color(0xFFEDE9FA)),
      ),
    );
    final double? old = await RealColorTextContrastGuideline.worstPixelRatio(
      t,
      find.text('DIL'),
    );
    final double? now = await RealColorTextContrastGuideline.worstRatio(
      t,
      find.text('DIL'),
    );
    // ignore: avoid_print
    print(
      'OST-192 gradyan DIL: eski(piksel-en-kötü)=$old yeni(kenar-medyanı)=$now',
    );
    expect(old, isNotNull);
    expect(now, isNotNull);
    // Yeni yöntem eskisinden KÖTÜ olamaz ters yönde gevşeme sınırı: medyan ≥
    // en kötü piksel; ayrıca gradyanda ikisi de eşik üstü kalır.
    expect(now!, greaterThanOrEqualTo(old!));
    expect(now, greaterThanOrEqualTo(4.5));
    handle.dispose();
  });

  testWidgets('kasıtlı düşük kontrast KIRMIZI (kapı gevşemedi)', (t) async {
    final handle = t.ensureSemantics();
    // Metin rengi gradyanın açık ucuna yakın: oran ≈ 1,4 → eşik altı.
    const Color fg = Color(0xFF7468B8);
    await _pump(
      t,
      gradient: _wide,
      text: const Text('DİL', style: TextStyle(fontSize: 9.5, color: fg)),
    );
    final double? worst = await RealColorTextContrastGuideline.worstRatio(
      t,
      find.text('DİL'),
    );
    expect(worst, isNotNull);
    expect(worst!, lessThan(4.5));
    await expectLater(
      t,
      doesNotMeetGuideline(const RealColorTextContrastGuideline()),
    );
    handle.dispose();
  });

  testWidgets('alfalı metin rengi bileşik ön planla ölçülür', (t) async {
    final handle = t.ensureSemantics();
    const Color solid = Color(0xFFEDE9FA);
    final Color faded = solid.withValues(alpha: .35);
    await _pump(
      t,
      flat: _darkEnd,
      // "DIL": noktalı İ'nin mürekkebi kutu dışına taşabilir (halkaya girer);
      // bu test yalnız alfa bileşimini sınar.
      text: Text('DIL', style: TextStyle(fontSize: 12, color: faded)),
    );
    final double? worst = await RealColorTextContrastGuideline.worstRatio(
      t,
      find.text('DIL'),
    );
    expect(worst, isNotNull);
    final Color composite = Color.alphaBlend(faded, _darkEnd);
    // Ham (alfasız) renkle oran çok yüksek olurdu; bileşikle ölçülmeli.
    expect(worst!, closeTo(_ratio(composite, _darkEnd), .2));
    expect(worst, lessThan(_ratio(solid, _darkEnd) - 1));
    handle.dispose();
  });

  // --- Ek kural (Orchestration H-33): kenar uzunluğunun ≥%25'ini KESİNTİSİZ
  // kaplayan düşük karşıtlık bölgesi KIRMIZI (medyan kenarın yarısından azını
  // kaplayan açık bölgeyi gizleyemesin). Konum "düşük" sayılır: o konumun
  // derinlik boyunca (3 px) medyanı eşik altı. Kenar-hizalı aralık: üst/alt için
  // kutunun x aralığı, sol/sağ için y aralığı; ring KÖŞE kareleri bu kuraldan
  // hariç (yuvarlak köşede zemin görünür; köşe karesi ≤3×3 px, kenarın <%25'i
  // olduğundan "köşe bahanesiyle" gizlenebilecek yer önemsizdir, yine de kenar
  // medyanına girer).
  Widget bandBeside(double bandHeight) => row(
    SizedBox(
      width: 9,
      height: 16,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SizedBox(width: 1),
          SizedBox(
            width: 8,
            height: bandHeight,
            child: const ColoredBox(color: neighbour),
          ),
        ],
      ),
    ),
  );

  testWidgets('(iii) kenarın ~%32\'ü açık gri bölge: KIRMIZI', (t) async {
    final handle = t.ensureSemantics();
    await _pump(t, flat: _darkEnd, text: bandBeside(8));
    final double? worst = await RealColorTextContrastGuideline.worstRatio(
      t,
      find.text('DIL'),
    );
    expect(worst, isNotNull);
    expect(worst!, lessThan(4.5), reason: '≥%25 kesintisiz düşük karşıtlık');
    await expectLater(
      t,
      doesNotMeetGuideline(const RealColorTextContrastGuideline()),
    );
    handle.dispose();
  });

  testWidgets('(iv) kenarın ~%12\'i açık gri bölge: GEÇER', (t) async {
    final handle = t.ensureSemantics();
    await _pump(t, flat: _darkEnd, text: bandBeside(3));
    final double? worst = await RealColorTextContrastGuideline.worstRatio(
      t,
      find.text('DIL'),
    );
    expect(worst, isNotNull);
    expect(worst!, greaterThanOrEqualTo(4.5), reason: '<%25 kesintisiz');
    await expectLater(
      t,
      meetsGuideline(const RealColorTextContrastGuideline()),
    );
    handle.dispose();
  });

  // H-34 (1): TOPLAM oran. Dört düşük + bir yüksek (kenara dik 1 px) + dört
  // düşük konum: en uzun seri kenarın %25'inin altında ama toplam ≥%25 →
  // KIRMIZI (seriyi 1 px'lik yüksek çizgiyle bölerek kural atlatılamaz).
  testWidgets('(vi) bölünmüş seri: 4 düşük + 1 yüksek + 4 düşük → KIRMIZI', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    Widget bar(double h) => SizedBox(
      width: 8,
      height: h,
      child: const ColoredBox(color: neighbour),
    );
    await _pump(
      t,
      flat: _darkEnd,
      text: row(
        SizedBox(
          width: 9,
          height: 16,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const SizedBox(width: 1),
              Column(
                children: <Widget>[bar(4), const SizedBox(height: 1), bar(4)],
              ),
            ],
          ),
        ),
      ),
    );
    final double? worst = await RealColorTextContrastGuideline.worstRatio(
      t,
      find.text('DIL'),
    );
    expect(worst, isNotNull);
    expect(worst!, lessThan(4.5), reason: 'toplam düşük konum ≥%25');
    await expectLater(
      t,
      doesNotMeetGuideline(const RealColorTextContrastGuideline()),
    );
    handle.dispose();
  });

  testWidgets(
    '(v) karşıtlığı yeterli hap biçimli düğme (yuvarlak köşe): GEÇER',
    (t) async {
      final handle = t.ensureSemantics();
      // Dar dolgu: metin halkası yuvarlak köşeye kadar iner, köşe karelerinde
      // açık sayfa zemini görünür; yine de yanlış KIRMIZI olmamalı.
      await _pump(
        t,
        flat: neighbour,
        text: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: const BoxDecoration(
            color: _darkEnd,
            borderRadius: BorderRadius.all(Radius.circular(999)),
          ),
          child: const Text(
            'DIL',
            style: TextStyle(fontSize: 16, color: Color(0xFFEDE9FA)),
          ),
        ),
      );
      final double? worst = await RealColorTextContrastGuideline.worstRatio(
        t,
        find.text('DIL'),
      );
      expect(worst, isNotNull);
      expect(
        worst!,
        greaterThanOrEqualTo(4.5),
        reason: 'köşe yüzünden kırmızı yok',
      );
      await expectLater(
        t,
        meetsGuideline(const RealColorTextContrastGuideline()),
      );
      handle.dispose();
    },
  );

  // Gözden geçiren ORTA-2: rengi değiştiren her üst öğe fail-closed olmalı
  // (bildirilen renk gerçek piksel değildir).
  for (final MapEntry<String, Widget Function(Widget)> w
      in <String, Widget Function(Widget)>{
        'FadeTransition': (Widget c) => FadeTransition(
          opacity: const AlwaysStoppedAnimation<double>(.5),
          child: c,
        ),
        'AnimatedOpacity': (Widget c) => AnimatedOpacity(
          opacity: .5,
          duration: const Duration(milliseconds: 1),
          child: c,
        ),
        'Opacity': (Widget c) => Opacity(opacity: .5, child: c),
        'ImageFiltered': (Widget c) => ImageFiltered(
          imageFilter: ColorFilter.mode(
            const Color(0x80000000),
            BlendMode.srcOver,
          ),
          child: c,
        ),
      }.entries) {
    testWidgets('fail-closed: ${w.key} altındaki metin çözümlenmez (null)', (
      t,
    ) async {
      final handle = t.ensureSemantics();
      await _pump(
        t,
        flat: _darkEnd,
        text: w.value(
          const Text(
            'DIL',
            style: TextStyle(fontSize: 16, color: Color(0xFFEDE9FA)),
          ),
        ),
      );
      final double? worst = await RealColorTextContrastGuideline.worstRatio(
        t,
        find.text('DIL'),
      );
      expect(worst, isNull, reason: '${w.key}: rengi değiştiren üst öğe');
      handle.dispose();
    });
  }

  // Gözden geçiren ORTA-4: doğrulanmış (proven) bir metin, ölçülemeyen düşük
  // kontrastlı başka metnin kırmızısını yutmamalı.
  testWidgets('ölçülemeyen düşük kontrastlı metin KIRMIZI kalır', (t) async {
    final handle = t.ensureSemantics();
    await _pump(
      t,
      flat: _darkEnd,
      text: const Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text('DIL', style: TextStyle(fontSize: 16, color: Color(0xFFEDE9FA))),
          Text.rich(
            TextSpan(
              children: <InlineSpan>[
                TextSpan(
                  text: 'AB',
                  style: TextStyle(color: Color(0xFF2A2545)),
                ),
                TextSpan(
                  text: 'CD',
                  style: TextStyle(color: Color(0xFF30294F)),
                ),
              ],
            ),
            style: TextStyle(fontSize: 16),
          ),
        ],
      ),
    );
    await expectLater(
      t,
      doesNotMeetGuideline(const RealColorTextContrastGuideline()),
    );
    handle.dispose();
  });

  // H-34 (3): köşe hariç tutma. Dar metin + tam yuvarlak (hap) düğme: üst/alt
  // kenarda köşe kareleri (3+3 px) kenarın ≥%25'i kadardır; köşe kareleri konum
  // kümesine girseydi (açık sayfa zemini görünür) yanlış KIRMIZI çıkardı.
  testWidgets(
    '(vii) dar metin + hap düğme: köşe kareleri seriye girmez, GEÇER',
    (t) async {
      final handle = t.ensureSemantics();
      await _pump(
        t,
        flat: neighbour,
        text: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
          decoration: const BoxDecoration(
            color: _darkEnd,
            borderRadius: BorderRadius.all(Radius.circular(999)),
          ),
          child: const Text(
            'I',
            style: TextStyle(fontSize: 10, color: Color(0xFFEDE9FA)),
          ),
        ),
      );
      final double? worst = await RealColorTextContrastGuideline.worstRatio(
        t,
        find.text('I'),
      );
      expect(worst, isNotNull);
      expect(
        worst!,
        greaterThanOrEqualTo(4.5),
        reason: 'köşe yüzünden kırmızı yok',
      );
      await expectLater(
        t,
        meetsGuideline(const RealColorTextContrastGuideline()),
      );
      handle.dispose();
    },
  );

  // H-34 (2): aynı metni taşıyan, ÖLÇÜLEMEYEN ikinci düğüm varken Flutter'ın
  // kırmızısı yutulmaz (ilk düğüm kanıtlı olsa bile).
  testWidgets('(viii) aynı metinli ölçülmemiş ikinci düğüm KIRMIZI kalır', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    await _pump(
      t,
      gradient: _wide,
      text: const Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            'DIL',
            style: TextStyle(fontSize: 9.5, color: Color(0xFFEDE9FA)),
          ),
          Opacity(
            opacity: .99,
            child: Text(
              'DIL',
              style: TextStyle(fontSize: 9.5, color: Color(0xFF7468B8)),
            ),
          ),
        ],
      ),
    );
    await expectLater(
      t,
      doesNotMeetGuideline(const RealColorTextContrastGuideline()),
    );
    handle.dispose();
  });

  testWidgets('fail-closed: karışık renkli Text.rich çözümlenmez (null)', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    await _pump(
      t,
      flat: _darkEnd,
      text: const Text.rich(
        TextSpan(
          children: <InlineSpan>[
            TextSpan(
              text: 'DI',
              style: TextStyle(color: Color(0xFFEDE9FA)),
            ),
            TextSpan(
              text: 'L',
              style: TextStyle(color: Color(0xFF3A3358)),
            ),
          ],
        ),
        style: TextStyle(fontSize: 12),
      ),
    );
    final double? worst = await RealColorTextContrastGuideline.worstRatio(
      t,
      find.byType(Text),
    );
    expect(worst, isNull, reason: 'çözümlenemeyen metinde "geçti" denmez');
    handle.dispose();
  });

  test('muafiyet dosyası ve sınıfı YOK; atlama listesi eklenmedi', () {
    expect(
      File('test/support/language_kicker_contrast_exemption.dart').existsSync(),
      isFalse,
      reason: 'OST-192: muafiyet silindi (ölçüm düzeltmesi onun yerini aldı)',
    );
    final hits = <String>[];
    for (final f in Directory('test').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.endsWith('real_color_text_contrast_test.dart')) continue;
      final s = f.readAsStringSync();
      if (s.contains('LanguageKickerExempt') ||
          s.contains('_languageKickerExemptId')) {
        hits.add(f.path);
      }
    }
    expect(hits, isEmpty, reason: 'muafiyet izi kalmamalı: $hits');
    final helper = File('test/support/real_color_text_contrast.dart');
    expect(helper.existsSync(), isTrue);
    final String src = helper.readAsStringSync();
    // Atlama YALNIZ gerçek renkle ölçülüp eşik üstü bulunmuş metinler için
    // (`proven`); sabit etiket / muaf liste taşımaz.
    expect(src.contains("'DİL'"), isFalse, reason: 'sabit etiket yok');
    expect(src.contains('exemptLabel'), isFalse, reason: 'muaf etiket yok');
    expect(
      RegExp(r'shouldSkipNode[\s\S]{0,600}proven\[').hasMatch(src),
      isTrue,
      reason: 'atlama yalnız doğrulanmış (proven) kümeyle yapılır',
    );
  });
}
