import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// TEK PİN TESTİ (OST-124, DEN-KT-31).
//
// Önce iki ayrı test vardı (`flutter_bundle_content_asset_reader_test.dart`
// içindeki `_corePin` ve `packages/ostinato_audio/test/dependency_pin_test`);
// ikisi de kendi sabitini taşıyordu ve ikisi de `motion_entitlements`
// descriptor'ını ile `motion_platform_signals` kilidini görmüyordu. Burada
// dört bağımsız çözümlemenin (uygulama, ostinato_audio, ostinato_posture,
// tools/dart_pilot) bütün Core descriptor ve kilitleri TEK sabite karşı
// denetlenir.
//
// PIN YÜKSELTMEK İÇİN DEĞİŞTİRİLECEK TEK YER: aşağıdaki dört sabit. Başka
// hiçbir yerde pin kopyası yoktur; eşitlik kapısı "ikisi aynı" yetmez, DIŞ bir
// çapa ister (MUT-A dersi: ikisini birlikte başka ref'e taşıyan düzenleme
// sessizce geçer).
//
// REF TAM 40-SHA OLMAK ZORUNDA (M-F-263 zeyil-2, M-F-265): pub git ref'lerini
// çözmez, STRING olarak karşılaştırır; kısaltılmış ref ile aynı paket iki ayrı
// kaynak sayılır.
// OST-058: core#31 (isteğe bağlı oturum deposu + kayıpsız göç yardımcısı);
// önceki pin 145e352.
// OST-229: core#49 (silme kutusunda isteğe bağlı "mağaza aboneliğini yönet"
// kısayolu; `packages/` altında yalnız motion_account değişir); önceki pin
// 3e932df.
// Hat 1 2026-12-13: core#69 (dependabot toplu; arada OST-093 dilim 1, OST-092,
// YENİ-17, YENİ-50), core#70 (YENİ-33 "Yula Lab" markası), core#71 (YENİ-24
// ders zarfı, yalnız ekleyici); önceki pin 387b182.
// OST-061: core#83 (zayıf ya da sızmış parola reddinde kendi iletisi, 14 dil;
// `packages/` altında yalnız motion_account değişir); arada core#81 ve core#75
// (yalnız test ve belge); önceki pin d8d63cc.
// O2-058-T2: core#95 (taşınan oturumun eski kopyası bir sonraki açılışa kadar
// kalır) ve core#92 (`supabase_flutter` 2.18.5; uygulamanın kendi satırı da
// aynı değişiklikte taşınır); core#87-#89 yalnız geliştirme bağımlılığı,
// aradakiler ve core#96 sunucu, araç ve belge; önceki pin 8e1e3d3.
// O2-058: core#113 (yerine eşi konan oturum yeniden denetlenir); arada O2-095-C1
// (hesap metinleri), kalanı sunucu, araç, test ve belge; önceki pin 6f3ccde.
// O2-052-R: core#114 (silinen hesabın aboneliği yalnız "Satın almaları geri
// yükle" ile taşınır, motion_entitlements); kalanı sunucu, araç, test ve
// belge; önceki pin 8add441.
// O2-059: core#118 (ödemeden önce sunucuya sorma, yaşı eksik satın almanın
// kendi reddi; motion_entitlements) ve core#117 (deneme denetimi); kalanı
// sunucu, araç, test ve belge; önceki pin 6bcbbda.
// O2-057: core#122 (Danimarka 15, bilinmeyen ülke 18; yaşını hiç yazmamış
// hesaba soru; `packages/` altında yalnız motion_account değişir). Bu pinle
// yayımdan ÖNCE `20261222180000` göçü canlı olmalı; önceki pin a82ccbf.
// O2-058: core#134 (oturum geri yükleme sırası; `packages/` altında yalnız
// motion_account değişir); arada core#120, #126, #129 ve #131-#133 yalnız
// sunucu, araç, test ve belge. Göç koşulu aynen geçerli; önceki pin 81ce82b.
// O2-116: core#137 (ağ yokken doğrulanmış kişi açık kalır; oturum geri yükleme
// sırası, `MotionSignOutNote`) ve core#138 (hukuk sayfaları okurun dilinde);
// `packages/` altında yalnız motion_account değişir; arada core#135 ve #136 yalnız sunucu, araç, test ve belge. Göç
// koşulu aynen geçerli; önceki pin f48b17c.
// O2-080: core#139 (hesap sayfasında yazı, alan ve düğme arasında boşluk;
// `packages/` altında yalnız motion_account değişir) ve core#140; kalanı sunucu,
// araç, test ve belge. Önceki pin 9105c2d.
// O2-116: core#143 (ağ yokken son doğrulanan kişi yedi gün açılır; hesap silme
// önce parolayı sorar) ve core#144 (silme isteği gitmeden önce bu kayıt
// silinir); `packages/` altında yalnız motion_account değişir; arada core#142
// (ebeveyn yolu metinleri) ve core#141 (sunucu işlevleri yeni anahtar adlarını
// okur). Göç koşulu aynen geçerli. Önceki pin 6e31d3d.
// O2-116: core#147 ve core#149 (hesap metinlerinde onaylı Türkçe ve Hintçe
// düzeltmeler; `packages/` altında yalnız motion_account değişir, davranış
// aynı); arada core#145 (sunucu işlevleri), core#146 (belge) ve core#148 (iş
// akışı). Yeni göç yok, göç koşulu aynen geçerli. Önceki pin 072ec32.
// OS-28: 2f66ab6, 9dfa71b'nin doğrudan çocuğu; Core main'e sonradan giren kamera
// kitaplığını getirmez. `packages/` altında yalnız motion_account değişir:
// silmeden önce son doğrulama kaydını temizlemenin beş saniyesi yalnız uygulama
// çalışırken sayılır. Göç koşulu aynen geçerli. Önceki pin 9dfa71b.
// OS-14: Core main 663af46 (core#150 ve core#151). `packages/` altında yalnız
// motion_camera değişir (0.4.1): MediaPipe Tasks iOS 0.10.33, Android 0.10.35.
// Önceki pin 2f66ab6.
const String _corePin = '663af469c2ea125b2ef1cb37b50062bb560ceb33';
const String _coreUrl = 'https://github.com/kocakkmustafa/motion-core.git';
const String _coreVersion = '0.13.0'; // motion_core kilit sürümü
const String _contentVersion = '0.1.0'; // motion_content kilit sürümü

/// Pinlenen her Core paketi (alt paket kilitlerinde yalnız motion_core vardır).
const List<String> _rootDescriptorPackages = <String>[
  'motion_account',
  'motion_core',
  'motion_camera',
  'motion_content',
  'motion_entitlements',
];

/// Kilitte görünen, descriptor'da olmayan geçişli Core paketi dahil.
const List<String> _rootLockPackages = <String>[
  ..._rootDescriptorPackages,
  'motion_platform_signals',
];

/// Yayımlanmış Core paketini yerel yola çeviren override bulunamaz.
const List<String> _forbiddenOverrides = _rootLockPackages;

class _Project {
  const _Project(
    this.name,
    this.dir,
    this.descriptorPackages,
    this.lockPackages,
  );

  final String name;
  final String dir;
  final List<String> descriptorPackages;
  final List<String> lockPackages;

  String get pubspec => '$dir/pubspec.yaml';
  String get lock => '$dir/pubspec.lock';
  String get overrides => '$dir/pubspec_overrides.yaml';
}

const List<_Project> _projects = <_Project>[
  _Project('app', '.', _rootDescriptorPackages, _rootLockPackages),
  _Project(
    'ostinato_audio',
    'packages/ostinato_audio',
    <String>['motion_core'],
    <String>['motion_core'],
  ),
  _Project(
    'ostinato_posture',
    'packages/ostinato_posture',
    <String>['motion_core'],
    <String>['motion_core'],
  ),
  _Project(
    'dart_pilot',
    'tools/dart_pilot',
    <String>['motion_core'],
    <String>['motion_core'],
  ),
];

/// `  <package>:` bloğu; paket TAM BİR KEZ geçmeli (ikinci geçiş, örneğin
/// `dependency_overrides` altında, belirsizliktir).
String? _block(String source, String package) {
  final List<RegExpMatch> matches = RegExp(
    '^  ${RegExp.escape(package)}:',
    multiLine: true,
  ).allMatches(source).toList();
  if (matches.length != 1) return null;
  final RegExpMatch start = matches.single;
  final RegExpMatch? next = RegExp(
    r'^  [A-Za-z_][A-Za-z0-9_]*:',
    multiLine: true,
  ).firstMatch(source.substring(start.end));
  return source.substring(
    start.start,
    next == null ? source.length : start.end + next.start,
  );
}

/// `<field>: <pin>` satırı, tırnaksız/çift/tek tırnaklı, tam bir kez.
int _pinFieldCount(String block, String field, String indent) {
  final String pin = RegExp.escape(_corePin);
  return RegExp(
    '^$indent$field: (?:$pin|"$pin"|\'$pin\')\\s*\$',
    multiLine: true,
  ).allMatches(block).length;
}

List<String> _descriptorProblems(String pubspec, String package) {
  final String? block = _block(pubspec, package);
  if (block == null) {
    return <String>['$package: pubspec.yaml içinde tam 1 blok olmalı'];
  }
  return <String>[
    if (_pinFieldCount(block, 'ref', '      ') != 1)
      '$package: descriptor ref $_corePin değil',
    if (!block.contains('url: $_coreUrl'))
      '$package: descriptor url $_coreUrl değil',
    if (!block.contains('path: packages/$package'))
      '$package: descriptor path packages/$package değil',
  ];
}

List<String> _lockProblems(String lock, String package, {String? version}) {
  final String? block = _block(lock, package);
  if (block == null) {
    return <String>['$package: pubspec.lock içinde tam 1 blok olmalı'];
  }
  return <String>[
    for (final String field in <String>['ref', 'resolved-ref'])
      if (_pinFieldCount(block, field, '      ') != 1)
        '$package: kilit $field $_corePin değil',
    if (!RegExp(r'^    source: git\s*$', multiLine: true).hasMatch(block))
      '$package: kilit source git değil',
    if (!block.contains(_coreUrl)) '$package: kilit url $_coreUrl değil',
    if (!block.contains('path: "packages/$package"'))
      '$package: kilit path packages/$package değil',
    if (version != null &&
        !RegExp(
          '^    version: "${RegExp.escape(version)}"\\s*\$',
          multiLine: true,
        ).hasMatch(block))
      '$package: kilit sürümü $version değil',
  ];
}

List<String> _overrideProblems(String overrides) => <String>[
  for (final String package in _forbiddenOverrides)
    if (RegExp(
      '^  ${RegExp.escape(package)}:',
      multiLine: true,
    ).hasMatch(overrides))
      '$package: yayımlanmış Core paketi override edilemez',
];

String _read(String path) {
  final File file = File(path);
  expect(
    file.existsSync(),
    isTrue,
    reason: '$path yok — önce ilgili klasörde `dart pub get` koştur',
  );
  return file.readAsStringSync();
}

String? _lockField(String lock, String package, String field) {
  final String? block = _block(lock, package);
  if (block == null) return null;
  return RegExp(
    '^\\s*$field:\\s*"?([^"\\s]+)"?',
    multiLine: true,
  ).firstMatch(block)?.group(1);
}

void main() {
  test('mühürlenen pin TAM 40-SHA (kısaltılmış ref iki kaynak sayılır)', () {
    expect(RegExp(r'^[0-9a-f]{40}$').hasMatch(_corePin), isTrue);
  });

  for (final _Project project in _projects) {
    group('${project.name}:', () {
      test('descriptor: her Core paketi mühürlenen refte', () {
        final String pubspec = _read(project.pubspec);
        final List<String> problems = <String>[
          for (final String package in project.descriptorPackages)
            ..._descriptorProblems(pubspec, package),
        ];
        expect(problems, isEmpty, reason: problems.join('\n'));
      });

      test('kilit: her Core paketi mühürlenen git commit\'ine çözülmüş', () {
        final String lock = _read(project.lock);
        final List<String> problems = <String>[
          for (final String package in project.lockPackages)
            ..._lockProblems(
              lock,
              package,
              version: switch (package) {
                'motion_core' => _coreVersion,
                'motion_content' => _contentVersion,
                _ => null,
              },
            ),
        ];
        expect(problems, isEmpty, reason: problems.join('\n'));
      });

      test('Core paketleri yerel yola override edilmemiş', () {
        final File file = File(project.overrides);
        if (!file.existsSync()) return;
        final List<String> problems = _overrideProblems(
          file.readAsStringSync(),
        );
        expect(problems, isEmpty, reason: problems.join('\n'));
      });
    });
  }

  test('dört kilit motion_core için AYNI resolved-ref ve ref\'i taşır', () {
    final Set<String?> resolved = <String?>{
      for (final _Project p in _projects)
        _lockField(_read(p.lock), 'motion_core', 'resolved-ref'),
    };
    final Set<String?> declared = <String?>{
      for (final _Project p in _projects)
        _lockField(_read(p.lock), 'motion_core', 'ref'),
    };
    expect(
      resolved,
      <String?>{_corePin},
      reason:
          'dört kilit AYNI ve mühürlenen resolved-ref\'e çözülmeli '
          '(pin yükseltmesi her pubspec.yaml\'da, sonra her klasörde '
          '`pub get`; M-F-82 / J-030 nüksü)',
    );
    expect(declared, <String?>{_corePin});
  });

  group('eşleştirici kendini sınar (kuralı gevşetemez)', () {
    String lockBlock({
      String ref = _corePin,
      String resolved = _corePin,
      String source = 'git',
      String path = 'packages/motion_core',
      String version = _coreVersion,
      String quote = '"',
    }) =>
        '  motion_core:\n'
        '    dependency: "direct main"\n'
        '    description:\n'
        '      path: "$path"\n'
        '      ref: $quote$ref$quote\n'
        '      resolved-ref: $quote$resolved$quote\n'
        '      url: "$_coreUrl"\n'
        '    source: $source\n'
        '    version: "$version"\n';

    String descriptor({String ref = _corePin, String path = 'motion_core'}) =>
        'dependencies:\n'
        '  motion_core:\n'
        '    git:\n'
        '      url: $_coreUrl\n'
        '      path: packages/$path\n'
        '      ref: $ref\n';

    test('doğru kilit ve descriptor temiz; tırnak biçimleri kabul', () {
      for (final String quote in <String>['', '"', "'"]) {
        expect(
          _lockProblems(
            lockBlock(quote: quote),
            'motion_core',
            version: _coreVersion,
          ),
          isEmpty,
        );
      }
      expect(_descriptorProblems(descriptor(), 'motion_core'), isEmpty);
    });

    test('yanlış SHA, kısaltılmış ref, yol kaynağı, yanlış sürüm kırmızı', () {
      final String wrong = '1' * 40;
      expect(_lockProblems(lockBlock(ref: wrong), 'motion_core'), isNotEmpty);
      expect(
        _lockProblems(lockBlock(resolved: wrong), 'motion_core'),
        isNotEmpty,
      );
      expect(
        _lockProblems(lockBlock(ref: _corePin.substring(0, 7)), 'motion_core'),
        isNotEmpty,
      );
      expect(
        _lockProblems(lockBlock(source: 'path'), 'motion_core'),
        isNotEmpty,
      );
      expect(
        _lockProblems(
          lockBlock(version: '0.0.1'),
          'motion_core',
          version: _coreVersion,
        ),
        isNotEmpty,
      );
      expect(
        _descriptorProblems(descriptor(ref: wrong), 'motion_core'),
        isNotEmpty,
      );
      expect(
        _descriptorProblems(
          descriptor(ref: _corePin.substring(0, 7)),
          'motion_core',
        ),
        isNotEmpty,
      );
    });

    test('eksik, yinelenen ya da başka yola işaret eden blok kırmızı', () {
      expect(_lockProblems('packages:\n', 'motion_core'), isNotEmpty);
      expect(
        _lockProblems(lockBlock() + lockBlock(), 'motion_core'),
        isNotEmpty,
        reason: 'ikinci blok (ör. override) belirsizliktir',
      );
      expect(_descriptorProblems('dependencies:\n', 'motion_core'), isNotEmpty);
      expect(
        _descriptorProblems(descriptor(path: 'motion_account'), 'motion_core'),
        isNotEmpty,
      );
    });

    test('platform_signals ve entitlements de aynı kapıdan geçer', () {
      for (final String package in <String>[
        'motion_platform_signals',
        'motion_entitlements',
      ]) {
        final String ok = lockBlock().replaceAll('motion_core', package);
        expect(_lockProblems(ok, package), isEmpty);
        final String bad = ok.replaceAll(_corePin, '2' * 40);
        expect(_lockProblems(bad, package), isNotEmpty);
        expect(
          _descriptorProblems(
            descriptor(
              ref: '2' * 40,
              path: package,
            ).replaceAll('  motion_core:', '  $package:'),
            package,
          ),
          isNotEmpty,
        );
      }
    });

    test('yerel yola override kırmızı; boş override temiz', () {
      expect(_overrideProblems('dependency_overrides:\n'), isEmpty);
      for (final String package in _forbiddenOverrides) {
        expect(
          _overrideProblems(
            'dependency_overrides:\n  $package:\n    path: ../motion-core\n',
          ),
          isNotEmpty,
          reason: package,
        );
      }
    });
  });
}
