import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// MİMARİ SINIR TESTİ (OST-124, DEN-KT-31 + Kılavuz §4 K2).
//
// Kabuk (`lib/`) ↔ alt paketler (`packages/*`) ↔ Core (`motion_*`) arasındaki
// import yönlerini dosya taramasıyla sabitler. Yasak bir import eklenince test
// KIRMIZI olur; kural gevşetilecekse bu dosya bilinçli düzenlenir.
//
// KURALLAR
//  K-A  lib/** (kabuk; kökteki tool/ ve integration_test/ dahil): Core yalnız beş izinli pakete (account, camera,
//       content, core, entitlements) ve yalnız PUBLIC kütüphanesi üzerinden
//       (`/src/` yok); `ostinato_audio` / `ostinato_posture` yalnız public
//       barrel'lerinden. Doğrudan `motion_platform_signals` gibi geçişli ya da
//       listede olmayan Core paketi yasak. Göreli import lib/ dışına çıkamaz.
//  K-B  packages/<p>/lib: uygulamayı (`package:ostinato/`) ve kardeş paketi
//       import edemez; Flutter'a (`package:flutter*`, dart:ui/html/js) bağımlı
//       olamaz (motor/kabuk ayrımı); Core'dan yalnız kendi izinli kümesi
//       (audio: hiçbiri, posture: motion_core), `/src/` yok.
//  K-C  packages/<p>/{test,tool,bin} ve tools/dart_pilot: uygulamayı ve kardeş
//       paketi import edemez; Core'dan yalnız `motion_core` (kendi paketinin
//       `src/` yolu serbesttir: kendi iç dosyası).
//  K-D  packages/ altına yeni bir paket eklenirse bu testte kuralı tanımlanana
//       dek KIRMIZI (sınırsız paket olmaz).

const Set<String> _appCore = <String>{
  'motion_account',
  'motion_camera',
  'motion_content',
  'motion_core',
  'motion_entitlements',
};
const Set<String> _appPackages = <String>{'ostinato_audio', 'ostinato_posture'};
const Map<String, Set<String>> _packageCoreInLib = <String, Set<String>>{
  'ostinato_audio': <String>{},
  'ostinato_posture': <String>{'motion_core'},
};
const Set<String> _flutterBoundDartLibs = <String>{
  'dart:ui',
  'dart:html',
  'dart:js',
  'dart:js_interop',
  'dart:js_util',
};

// Yönerge satır başında YA DA `;` sonrasında olabilir (`import 'a'; import 'b';`
// tek satırda ikinci import kaçmasın). Yorumlar önce ayıklanır.
final RegExp _directive = RegExp(
  r'''(?:^|;)\s*(?:import|export|part)\s+['"]([^'"]+)['"]''',
  multiLine: true,
);
final RegExp _blockComment = RegExp(r'/\*[\s\S]*?\*/');
// `file:///x` ve `https://` içindeki `//` yorum değildir.
final RegExp _lineComment = RegExp(r'''(?<![:'"\w/])//[^\n]*''');
final RegExp _conditional = RegExp(
  r'''if\s*\(\s*dart\.library\.[A-Za-z_.]+(?:\s*==\s*['"][^'"]*['"])?\s*\)\s*['"]([^'"]+)['"]''',
);

List<String> _uris(String raw) {
  final String source = raw
      .replaceAll(_blockComment, ' ')
      .replaceAll(_lineComment, '');
  return <String>[
    for (final RegExpMatch m in _directive.allMatches(source)) m.group(1)!,
    for (final RegExpMatch m in _conditional.allMatches(source)) m.group(1)!,
  ];
}

bool _escapes(String path, String uri, List<String> allowedPrefixes) {
  final Uri resolved = Uri.parse('file:///r/$path').resolve(uri);
  return !allowedPrefixes.any((String p) => resolved.path.startsWith('/r/$p'));
}

/// Uygulamanın kendi ağacı: kabuk, araç betikleri ve testleri birbirine
/// göreli import edebilir; `packages/` ve dışarı göreli sızamaz.
const List<String> _appTree = <String>[
  'lib/',
  'tool/',
  'test/',
  'integration_test/',
];

/// [path] depo köküne göre POSIX yolu (ör. `lib/app/x.dart`).
List<String> _fileViolations(String path, String source) {
  final List<String> out = <String>[];
  void bad(String uri, String rule) => out.add('$path: $rule → $uri');

  final RegExpMatch? pkgScope = RegExp(
    r'^packages/([^/]+)/(lib|test|tool|bin|example|benchmark)/',
  ).firstMatch(path);
  // Kabuk tarafı: lib/ ile kökteki tool/ ve integration_test/ (aynı K-A).
  final RegExpMatch? appScope = RegExp(
    r'^(lib|tool|integration_test)/',
  ).firstMatch(path);
  final bool app = appScope != null;
  final bool pilot = path.startsWith('tools/dart_pilot/');
  if (!app && pkgScope == null && !pilot) return out;
  final String? pkg = pkgScope?.group(1);
  final bool pkgLib = pkgScope?.group(2) == 'lib';
  final List<String> allowedPrefix = app
      ? (appScope.group(1) == 'lib' ? <String>['lib/'] : _appTree)
      : pilot
      ? <String>['tools/dart_pilot/']
      : <String>[pkgLib ? 'packages/$pkg/lib/' : 'packages/$pkg/'];

  if (pkg != null && !_packageCoreInLib.containsKey(pkg)) {
    out.add('$path: K-D paket sınır kuralı tanımsız ($pkg)');
    return out;
  }

  for (final String uri in _uris(source)) {
    if (uri.startsWith('package:')) {
      final String rest = uri.substring('package:'.length);
      final int slash = rest.indexOf('/');
      final String name = slash < 0 ? rest : rest.substring(0, slash);
      final String inner = slash < 0 ? '' : rest.substring(slash + 1);
      final bool deep = inner.startsWith('src/');

      if (app) {
        if (name.startsWith('ostinato_') && !_appPackages.contains(name)) {
          bad(uri, 'K-A tanımsız ostinato paketi');
        } else if (_appPackages.contains(name) && deep) {
          bad(uri, 'K-A paket iç dosyası (yalnız public barrel)');
        } else if (name.startsWith('motion_') && !_appCore.contains(name)) {
          bad(uri, 'K-A Core sınırı: izinli Core paketi değil');
        } else if (name.startsWith('motion_') && deep) {
          bad(uri, 'K-A Core iç dosyası (yalnız public kütüphane)');
        }
        continue;
      }
      // Alt paket ve pilot kapsamı (K-B / K-C)
      final String rule = pkgLib ? 'K-B' : 'K-C';
      if (name == 'ostinato') {
        bad(uri, '$rule paket uygulamayı import edemez');
      } else if (name.startsWith('ostinato_') && name != pkg) {
        if (pilot && _appPackages.contains(name) && !deep) continue;
        bad(uri, '$rule paketler birbirini import edemez');
      } else if (name.startsWith('motion_')) {
        final Set<String> allowed = pkgLib
            ? _packageCoreInLib[pkg]!
            : <String>{'motion_core'};
        if (!allowed.contains(name)) {
          bad(uri, '$rule Core sınırı: izinli Core paketi değil');
        } else if (deep) {
          bad(uri, '$rule Core iç dosyası (yalnız public kütüphane)');
        }
      } else if (pkgLib &&
          (name == 'flutter' ||
              name.startsWith('flutter_') ||
              name == 'integration_test')) {
        bad(uri, 'K-B paket Flutter\'a bağımlı olamaz');
      }
    } else if (uri.startsWith('dart:')) {
      if (pkgLib && _flutterBoundDartLibs.contains(uri)) {
        bad(uri, 'K-B paket Flutter/web çalışma zamanına bağımlı olamaz');
      }
    } else if (uri.startsWith('file:') || uri.startsWith('/')) {
      bad(uri, 'mutlak yol import');
    } else if (!uri.contains(':') && _escapes(path, uri, allowedPrefix)) {
      bad(uri, 'göreli import kendi kökünün dışına çıkıyor');
    }
  }
  return out;
}

List<String> _violations(Map<String, String> files) => <String>[
  for (final MapEntry<String, String> e in files.entries)
    ..._fileViolations(e.key, e.value),
];

/// Taranan dosyalar. `OST_ARCH_ROOT` yalnız KASITLI-KIRMIZI kanıtı için ayrı
/// bir kopyayı gösterir (CI'da tanımsızdır; varsayılan = depo kökü).
Map<String, String> _scan(String root) {
  final Map<String, String> files = <String, String>{};
  void add(Directory dir) {
    if (!dir.existsSync()) return;
    for (final FileSystemEntity e in dir.listSync(recursive: true)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      final String rel = e.path
          .substring(Directory(root).path.length)
          .replaceAll('\\', '/')
          .replaceFirst(RegExp(r'^/+'), '');
      if (rel.contains('/.dart_tool/') || rel.contains('/build/')) continue;
      files[rel] = e.readAsStringSync();
    }
  }

  for (final String top in <String>['lib', 'tool', 'integration_test']) {
    add(Directory('$root/$top'));
  }
  final Directory packages = Directory('$root/packages');
  if (packages.existsSync()) {
    for (final FileSystemEntity p in packages.listSync()) {
      if (p is! Directory) continue;
      for (final String sub in <String>[
        'lib',
        'test',
        'tool',
        'bin',
        'example',
        'benchmark',
      ]) {
        add(Directory('${p.path}/$sub'));
      }
    }
  }
  add(Directory('$root/tools/dart_pilot'));
  return files;
}

Set<String> _packageNames(String root) => <String>{
  for (final FileSystemEntity e in Directory('$root/packages').listSync())
    if (e is Directory) e.uri.pathSegments.where((s) => s.isNotEmpty).last,
};

void main() {
  final String root = Platform.environment['OST_ARCH_ROOT'] ?? '.';

  test('gerçek ağaç: lib ↔ packages ↔ Core import sınırları temiz', () {
    final Map<String, String> files = _scan(root);
    // Tarama boş kalıp sessizce geçmesin (dizin taşınırsa kırmızı).
    expect(
      files.keys.where((String k) => k.startsWith('lib/app/')).length,
      greaterThan(100),
    );
    for (final String p in _packageCoreInLib.keys) {
      expect(
        files.keys.where((String k) => k.startsWith('packages/$p/lib/')),
        isNotEmpty,
        reason: '$p/lib taranmadı',
      );
    }
    final List<String> violations = _violations(files);
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('K-D: packages/ altındaki her paketin sınır kuralı tanımlı', () {
    expect(_packageNames(root), _packageCoreInLib.keys.toSet());
  });

  group('kasıtlı yasak import kırmızı (bellek içi sabotaj)', () {
    const String ok = "import 'dart:async';\n";
    void red(String path, String import, String ruleTag) {
      final List<String> v = _fileViolations(path, '$ok$import\n');
      expect(v, hasLength(1), reason: '$path ← $import');
      expect(v.single, contains(ruleTag));
    }

    test('K-A kabuk', () {
      red(
        'lib/app/x.dart',
        "import 'package:ostinato_audio/src/pitch/yin.dart';",
        'K-A',
      );
      red(
        'lib/app/x.dart',
        "import 'package:ostinato_posture/src/contract.dart';",
        'K-A',
      );
      red(
        'lib/app/x.dart',
        "import 'package:motion_core/src/clock.dart';",
        'K-A',
      );
      red(
        'lib/app/x.dart',
        "import 'package:motion_platform_signals/motion_platform_signals.dart';",
        'K-A',
      );
      red(
        'lib/app/x.dart',
        "import 'package:ostinato_extra/ostinato_extra.dart';",
        'K-A',
      );
      red('lib/app/x.dart', "import '../../../motion-core/a.dart';", 'dışına');
      red('lib/app/x.dart', "export 'file:///elsewhere/a.dart';", 'mutlak');
      red(
        'lib/app/x.dart',
        "import 'stub.dart'\n"
            "    if (dart.library.io) 'package:motion_core/src/io.dart';",
        'K-A',
      );
    });

    test('K-B paket lib', () {
      red(
        'packages/ostinato_audio/lib/a.dart',
        "import 'package:ostinato/app/content.dart';",
        'K-B',
      );
      red(
        'packages/ostinato_audio/lib/a.dart',
        "import 'package:ostinato_posture/ostinato_posture.dart';",
        'K-B',
      );
      red(
        'packages/ostinato_posture/lib/a.dart',
        "import 'package:ostinato_audio/ostinato_audio.dart';",
        'K-B',
      );
      red(
        'packages/ostinato_audio/lib/a.dart',
        "import 'package:flutter/widgets.dart';",
        'K-B',
      );
      red('packages/ostinato_posture/lib/a.dart', "import 'dart:ui';", 'K-B');
      red(
        'packages/ostinato_audio/lib/a.dart',
        "import 'package:motion_core/motion_core.dart';",
        'K-B',
      );
      red(
        'packages/ostinato_posture/lib/a.dart',
        "import 'package:motion_camera/motion_camera.dart';",
        'K-B',
      );
      red(
        'packages/ostinato_posture/lib/a.dart',
        "import 'package:motion_core/src/x.dart';",
        'K-B',
      );
      red(
        'packages/ostinato_audio/lib/a.dart',
        "import '../../ostinato_posture/lib/ostinato_posture.dart';",
        'dışına',
      );
    });

    test('K-C paket test/tool ve pilot', () {
      red(
        'packages/ostinato_audio/test/a_test.dart',
        "import 'package:ostinato/app/content.dart';",
        'K-C',
      );
      red(
        'packages/ostinato_audio/tool/a.dart',
        "import 'package:ostinato_posture/ostinato_posture.dart';",
        'K-C',
      );
      red(
        'tools/dart_pilot/bin/a.dart',
        "import 'package:ostinato/app/content.dart';",
        'K-C',
      );
      red(
        'packages/ostinato_audio/test/a_test.dart',
        "import 'package:motion_camera/motion_camera.dart';",
        'K-C',
      );
    });

    test(
      'kaçırma biçimleri: satır içi ikinci import, yorum içi blok, tool/',
      () {
        red(
          'lib/app/x.dart',
          "import 'package:ostinato_audio/ostinato_audio.dart'; "
              "import 'package:motion_platform_signals/x.dart';",
          'K-A',
        );
        red(
          'lib/app/x.dart',
          "/* eski */ import 'package:ostinato_posture/src/contract.dart';",
          'K-A',
        );
        red(
          'tool/replay.dart',
          "import 'package:ostinato_audio/src/pitch/yin.dart';",
          'K-A',
        );
        red(
          'integration_test/boot_test.dart',
          "import 'package:motion_core/src/clock.dart';",
          'K-A',
        );
        red(
          'packages/ostinato_audio/example/a.dart',
          "import 'package:ostinato/app/content.dart';",
          'K-C',
        );
        red(
          'packages/ostinato_audio/benchmark/a.dart',
          "import 'package:ostinato_posture/ostinato_posture.dart';",
          'K-C',
        );
      },
    );

    test('K-D tanımsız paket', () {
      final List<String> v = _fileViolations(
        'packages/ostinato_yeni/lib/a.dart',
        "import 'dart:async';\n",
      );
      expect(v.single, contains('K-D'));
    });
  });

  group('izinli kullanım yeşil (kural fazla geniş kapatmaz)', () {
    void green(String path, String source) => expect(
      _fileViolations(path, source),
      isEmpty,
      reason: '$path\n$source',
    );

    test('kabuk', () {
      green(
        'lib/app/x.dart',
        "import 'package:motion_account/motion_account.dart' show A;\n"
            "import 'package:motion_core/motion_core.dart' as core;\n"
            "import 'package:ostinato_audio/ostinato_audio.dart';\n"
            "import 'package:ostinato/app/y.dart';\n"
            "import '../y.dart';\n"
            "export 'z.dart';\n",
      );
    });

    test('paket kendi iç dosyası ve izinli Core', () {
      green(
        'packages/ostinato_audio/test/a_test.dart',
        "import 'package:ostinato_audio/src/harmony/chord_string_checker.dart';\n"
            "import 'package:motion_core/motion_core.dart';\n",
      );
      green(
        'packages/ostinato_posture/lib/a.dart',
        "import 'package:motion_core/motion_core.dart' as core;\n"
            "import 'dart:async';\nimport 'b.dart';\n",
      );
      green(
        'tools/dart_pilot/bin/a.dart',
        "import 'package:ostinato_audio/ostinato_audio.dart';\n"
            "import 'package:motion_core/motion_core.dart';\n",
      );
    });

    test('tool/ uygulamanın kendi test/ ağacını göreli import edebilir', () {
      green(
        'tool/ux_render_test.dart',
        "import '../test/support/localized_widget_ready.dart';\n",
      );
      expect(
        _fileViolations(
          'tool/x.dart',
          "import '../packages/ostinato_audio/lib/ostinato_audio.dart';\n",
        ),
        hasLength(1),
        reason: 'packages/ içine göreli sızma yasak kalır',
      );
    });

    test('yorum satırındaki ve blok yorumdaki import sayılmaz', () {
      green(
        'lib/app/x.dart',
        "// import 'package:motion_core/src/clock.dart';\n"
            "/* import 'package:ostinato_audio/src/pitch/yin.dart'; */\n"
            "import 'package:motion_core/motion_core.dart'; // not\n",
      );
      green(
        'tool/replay.dart',
        "import 'package:ostinato_audio/ostinato_audio.dart';\n",
      );
    });

    test('kapsam dışı dosya yok sayılır', () {
      green(
        'test/x_test.dart',
        "import 'package:ostinato_audio/src/pitch/yin.dart';\n",
      );
    });
  });
}
