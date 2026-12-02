// OST-009 düzeneği — hücre tablosunu Markdown'a çevirir. Yalnız sayı ve atıf
// satırı yazar; kişi adı, konum ya da adres yazılmaz.
import 'dart:convert';

String _pct(Object? v) {
  if (v is! num) return '—';
  return '${(v * 100).toStringAsFixed(1)}%';
}

String _num(Object? v, [int digits = 2]) =>
    v is num ? v.toStringAsFixed(digits) : '—';

String _rate(Object? o) {
  if (o is! Map) return '—';
  return '${_pct(o['oran'])} [${_pct(o['ga_alt'])}–${_pct(o['ga_ust'])}] (${o['basari']}/${o['n']})';
}

String _stat(Object? o, [int digits = 2]) {
  if (o is! Map) return '—';
  return '${_num(o['deger'], digits)} [${_num(o['ga_alt'], digits)}–${_num(o['ga_ust'], digits)}] (n=${o['n']}, küme=${o['kume']})';
}

/// [result] = `aggregate()` çıktısı. [attribution]: CC BY atıf satırları.
String renderMarkdown(
  Map<String, Object?> result, {
  required String title,
  List<String> attribution = const [],
}) {
  final b = StringBuffer();
  final label = result['etiket'] as String;
  b
    ..writeln('# $title')
    ..writeln()
    ..writeln(
      '> **$label.** Her satır bu etiketi taşır; eşiğe dayanak değildir.',
    )
    ..writeln();
  final c = result['sayim'] as Map<String, Object?>;
  b
    ..writeln('## Sayım')
    ..writeln()
    ..writeln('- işlenen kayıt: ${c['islenen_kayit']}')
    ..writeln('- işlenen olay: ${jsonEncode(c['islenen_olay'])}')
    ..writeln('- onset ölçülen kayıt: ${c['onset_olculen_kayit']}')
    ..writeln(
      '- oda tabanı yöntemi (kayıt girdisi sayısı): '
      '${jsonEncode(c['oda_tabani_yontemi'])}',
    );
  final skipped = c['atlanan'] as List;
  final failed = c['hatali'] as List;
  b.writeln('- atlanan: ${skipped.length}');
  for (final s in skipped.take(20)) {
    b.writeln('  - ${s['kayit']} / ${s['olay']}: ${s['neden']}');
  }
  if (skipped.length > 20) b.writeln('  - … (+${skipped.length - 20})');
  b.writeln('- hatalı: ${failed.length}');
  for (final s in failed.take(20)) {
    b.writeln('  - ${s['kayit']} / ${s['olay']}: ${s['hata']}');
  }
  b.writeln();
  final bs = result['bootstrap'] as Map<String, Object?>;
  b
    ..writeln(
      'GA yöntemi: oranlarda Wilson %95; yüzdeliklerde ${bs['kume']} düzeyinde '
      'küme bootstrap (${bs['cekim']} çekim, tohum ${bs['tohum']}).',
    )
    ..writeln();
  final cells = result['hucreler'] as List;
  for (final cell in cells) {
    final m = cell as Map<String, Object?>;
    b
      ..writeln(
        '## ${m['cihaz']} × ${m['enstruman']} × ${m['ortam']} · ${m['kaynak']}',
      )
      ..writeln()
      ..writeln(
        '${m['etiket']} · lisans: ${(m['lisans'] as List).join(', ')} · kayıt: ${m['kayit']}',
      )
      ..writeln();
    for (final (key, title) in const [
      ('akort', 'Akort'),
      ('referans_ton', 'Referans tonu (R)'),
    ]) {
      final tun = m[key];
      if (tun is! Map<String, Object?>) continue;
      final abs = tun['mutlak_hata_cent'] as Map;
      final tm = tun['ilk_guvenli_okuma_ms'] as Map;
      final band = tun['bant'] as Map;
      final tuned = band['akortlu_sinif_(|ref|<=2c)'] as Map;
      final off = band['akortsuz_sinif_(|ref|>=8c)'] as Map;
      final mid = band['orta_sinif_(2<|ref|<8c)'] as Map;
      b
        ..writeln(
          '**$title** (olay ${tun['olay']}, küme ${tun['kume']}, güvenli okuma ${tun['guvenli_okuma']})',
        )
        ..writeln()
        ..writeln('| ölçüt | değer [GA] |')
        ..writeln('|---|---|')
        ..writeln('| ret (güvenli okuma yok) | ${_rate(tun['ret'])} |')
        ..writeln(
          '| ret nedeni (son okuma türü) | ${jsonEncode(tun['ret_nedeni_(son_okuma_turu)'])} |',
        )
        ..writeln('| \\|hata\\| medyan (c) | ${_stat(abs['medyan'])} |')
        ..writeln('| \\|hata\\| p90 (c) | ${_stat(abs['p90'])} |')
        ..writeln('| \\|hata\\| p95 (c) | ${_stat(abs['p95'])} |')
        ..writeln('| ilk güvenli okuma p50 (ms) | ${_stat(tm['p50'], 0)} |')
        ..writeln('| ilk güvenli okuma p95 (ms) | ${_stat(tm['p95'], 0)} |')
        ..writeln(
          '| bant paydası (güvenli okuma ve doğru tel) | ${tun['bant_paydasi_(guvenli+dogru_tel)']} |',
        )
        ..writeln(
          '| akortlu sınıf (\\|ref\\|≤2 c, n=${tuned['n']}, küme=${tuned['kume']}): "akortlu" denen | ${_rate(tuned['akortlu_denen'])} |',
        )
        ..writeln(
          '| akortsuz sınıf (\\|ref\\|≥8 c, n=${off['n']}, küme=${off['kume']}): doğru hüküm | ${_rate(off['dogru_hukum_(akortlu_degil+yon_dogru)'])} |',
        )
        ..writeln(
          '| akortsuz sınıf: yanlış "akortlu" | ${_rate(off['yanlis_akortlu'])} |',
        )
        ..writeln(
          '| akortsuz sınıf: yanlış yön | ${_rate(off['yanlis_yon'])} |',
        )
        ..writeln(
          '| orta sınıf (2–8 c, n=${mid['n']}, küme=${mid['kume']}): "akortlu" denen | ${_rate(mid['akortlu_denen'])} |',
        )
        ..writeln(
          '| tel doğru (otomatik kilit; küme=${tun['tel_dogru_kume']}) | ${_rate(tun['tel_dogru'])} |',
        )
        ..writeln(
          '| yanlış hüküm (O3: yanlış "akortlu" ∪ yanlış yön ∪ yanlış tel; payda = tüm akort olayı) | ${_rate(tun['yanlis_hukum_(o3)'])} |',
        )
        ..writeln(
          '| yanlış hüküm dökümü | ${jsonEncode(tun['yanlis_hukum_dokumu'])} |',
        )
        ..writeln();
    }
    for (final (key, suffix) in const [
      ('nota_pratik', ''),
      ('nota_pratik_izole', ' — izole notalar (komşu ≥ 600 ms)'),
      ('nota_pratik_yakin', ' — yakın notalar (komşu < 600 ms)'),
    ]) {
      final nj = m[key];
      if (nj is! Map<String, Object?>) continue;
      final w = nj['yanlis_kabul_(ayni_ses,_yanlis_hedef)'] as Map;
      b
        ..writeln(
          '**Nota · pratik yargısı$suffix** (olay ${nj['olay']}, küme ${nj['kume']})',
        )
        ..writeln()
        ..writeln('| ölçüt | değer [GA] |')
        ..writeln('|---|---|')
        ..writeln('| doğru hedefte doğru | ${_rate(nj['dogru'])} |')
        ..writeln('| farklı nota | ${_rate(nj['farkli_nota'])} |')
        ..writeln('| duyulamadı | ${_rate(nj['duyulamadi'])} |')
        ..writeln(
          '| duyulamadı nedeni | ${jsonEncode(nj['duyulamadi_nedeni'])} |',
        )
        ..writeln('| yanlış kabul (hedef −12 yt) | ${_rate(w['-12'])} |')
        ..writeln('| yanlış kabul (hedef −1 yt) | ${_rate(w['-1'])} |')
        ..writeln('| yanlış kabul (hedef +1 yt) | ${_rate(w['+1'])} |')
        ..writeln('| yanlış kabul (hedef +12 yt) | ${_rate(w['+12'])} |')
        ..writeln(
          '| yanlış kabul, birleşik (4 hedeften en az biri; payda = nota) | ${_rate(nj['yanlis_kabul_birlesik'])} |',
        )
        ..writeln(
          '| yanlış hüküm (O3: yanlış ret ∪ birleşik yanlış kabul; payda = yanlış hedef denenen nota) | ${_rate(nj['yanlis_hukum_(o3)'])} |',
        )
        ..writeln(
          '| yanlış hüküm dökümü | ${jsonEncode(nj['yanlis_hukum_dokumu'])} |',
        )
        ..writeln();
    }
    for (final (key, suffix) in const [
      ('nota_gozlem', ''),
      ('nota_gozlem_izole', ' — izole notalar (komşu ≥ 600 ms)'),
      ('nota_gozlem_yakin', ' — yakın notalar (komşu < 600 ms)'),
    ]) {
      final no = m[key];
      if (no is! Map<String, Object?>) continue;
      b
        ..writeln(
          '**Nota · gözlem yolu$suffix** (olay ${no['olay']}, küme ${no['kume']})',
        )
        ..writeln()
        ..writeln('| ölçüt | değer [GA] |')
        ..writeln('|---|---|')
        ..writeln('| doğru gözlem | ${_rate(no['dogru_gozlem'])} |')
        ..writeln('| farklı gözlem | ${_rate(no['farkli_gozlem'])} |')
        ..writeln('| gözlem yok | ${_rate(no['gozlem_yok'])} |')
        ..writeln();
    }
    final on = m['onset'];
    if (on is Map<String, Object?>) {
      final e = on['hata_ms_mutlak'] as Map;
      b
        ..writeln(
          '**Onset** (±50 ms; kayıt ${on['kayit']}, referans ${on['referans']})',
        )
        ..writeln()
        ..writeln('| ölçüt | değer [GA] |')
        ..writeln('|---|---|')
        ..writeln(
          '| eşleşen / kaçan / fazla | ${on['eslesen']} / ${on['kacan']} / ${on['fazla']} |',
        )
        ..writeln('| F | ${_stat(on['F'], 3)} |')
        ..writeln('| \\|hata\\| medyan (ms) | ${_stat(e['medyan'], 1)} |')
        ..writeln('| \\|hata\\| p95 (ms) | ${_stat(e['p95'], 1)} |')
        ..writeln();
    }
  }
  if (attribution.isNotEmpty) {
    b
      ..writeln('## Atıf ve lisans')
      ..writeln();
    for (final a in attribution) {
      b.writeln('- $a');
    }
  }
  return b.toString();
}
