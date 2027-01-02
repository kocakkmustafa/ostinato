import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motion_content/motion_content.dart';

import '../tool/build_guitar_integrity_manifest.dart' as generator;

// OST-087 (DEN-GV-17): paketlenen `content/v1/` dosyaları manifestte olmalı;
// "paketlenen = manifestli". Manifest AMACI: BOZULMA TESPİTİ (imzasız, aynı
// pakette); kilit atlatmaya karşı koruma DEĞİLDİR (docs/gates/content-manifest-risk.md).

const _gtr = 'content/v1/gtr';
const _ear = 'content/v1/ear';
const _voc = 'content/v1/voc';
const _pno = 'content/v1/pno';

Future<Directory> _root({bool pubspec = true}) async {
  final root = await Directory.systemTemp.createTemp('ostinato-packaging-');
  addTearDown(() => root.delete(recursive: true));
  for (final path in generator.courseIntegrityAssets.values) {
    await _write(root, path, '{"course":0}\n');
  }
  await _write(root, '$_gtr/g1.json', '{"g":1}\n');
  await _write(root, '$_gtr/g2.json', '{"g":2}\n');
  await _write(root, '$_ear/e1.json', '{"e":1}\n');
  await _write(root, '$_voc/v1.json', '{"v":1}\n');
  await _write(root, '$_pno/p1.json', '{"p":1}\n');
  await _write(root, 'content/v1/old/o1.json', '{"o":1}\n'); // paketsiz
  if (pubspec) {
    await _write(
      root,
      'pubspec.yaml',
      'flutter:\n  assets:\n    - assets/l10n/\n    - $_gtr/\n    - $_ear/\n    - $_voc/\n    - $_pno/\n    - assets/motion_content/manifest.json\n',
    );
  }
  return root;
}

Future<void> _write(Directory root, String path, String body) async {
  final file = File('${root.path}/$path');
  await file.parent.create(recursive: true);
  await file.writeAsString(body);
}

Future<List<String>> _manifestPaths(Directory root) async {
  final bytes = await generator.buildCourseIntegrityManifest(root);
  final manifest = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  return <String>[
    for (final asset in manifest['assets'] as List) asset['path'] as String,
  ];
}

void main() {
  test(
    'packaged directories are exactly gtr, ear, voc and pno, in reviewed order',
    () {
      expect(generator.packagedContentDirectories, <String>[
        _gtr,
        _ear,
        _voc,
        _pno,
      ]);
    },
  );

  test(
    'every packaged content/v1 file is a manifest member (real tree)',
    () async {
      final manifest =
          jsonDecode(
                File('assets/motion_content/manifest.json').readAsStringSync(),
              )
              as Map<String, dynamic>;
      final members = <String>{
        for (final asset in manifest['assets'] as List) asset['path'] as String,
      };
      final onDisk = <String>{
        for (final dir in <String>[_gtr, _ear, _voc, _pno])
          for (final entity in Directory(dir).listSync())
            if (entity is File && !entity.path.endsWith('.DS_Store'))
              entity.path.replaceAll('\\', '/'),
      };
      final courses = generator.courseIntegrityAssets.values.toSet();
      final packaged = members.difference(courses);
      expect(
        onDisk,
        isNotEmpty,
        reason: 'gtr + ear + voc + pno paketlenen dosyalar',
      );
      // Küme eşitliği (sayı sabiti yok: içerik değişince yalnız manifest
      // tazelenir): diskte olup manifestte olmayan da, manifestte olup
      // diskten silinen de kırmızıdır.
      expect(
        onDisk.difference(packaged),
        isEmpty,
        reason: 'manifest dışında paketlenen içerik',
      );
      expect(
        packaged.difference(onDisk),
        isEmpty,
        reason: 'diskte olmayan dosya manifestte kalmış',
      );
    },
  );

  test('fixture: members are sorted by path and ids are pkg.<path>', () async {
    final root = await _root();
    final bytes = await generator.buildCourseIntegrityManifest(root);
    final manifest = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final packaged = <Map<String, dynamic>>[
      for (final asset in manifest['assets'] as List)
        if ((asset['path'] as String).startsWith('content/v1/'))
          asset as Map<String, dynamic>,
    ];
    // Sıralı liste: ear, gtr'den önce gelir (sort kaldırılırsa dizin sırası
    // gtr, ear olur ve bu test kırmızıdır).
    expect(await generator.packagedContentFiles(root), <String>[
      '$_ear/e1.json',
      '$_gtr/g1.json',
      '$_gtr/g2.json',
      '$_pno/p1.json',
      '$_voc/v1.json',
    ]);
    expect(packaged.map((a) => a['id']).toSet(), <String>{
      'pkg.content.v1.ear.e1.json',
      'pkg.content.v1.gtr.g1.json',
      'pkg.content.v1.gtr.g2.json',
      'pkg.content.v1.pno.p1.json',
      'pkg.content.v1.voc.v1.json',
    });
  });

  test('fixture: subdirectories and .DS_Store are not members', () async {
    final root = await _root();
    await _write(
      root,
      '$_gtr/sub/deep.json',
      '{"d":1}\n',
    ); // Flutter paketlemez
    await _write(root, '$_gtr/.DS_Store', 'x'); // Flutter paketlemez
    final paths = await _manifestPaths(root);
    expect(paths.where((p) => p.contains('/sub/')), isEmpty);
    expect(paths.where((p) => p.contains('.DS_Store')), isEmpty);
    expect(paths.length, 1 + 5); // 1 yazılı kurs (gitar) + 5 paketli dosya
  });

  test(
    'fixture: a symlink or hidden file in a packaged dir is refused',
    () async {
      final root = await _root();
      final target = File('${root.path}/target.json')
        ..writeAsStringSync('{}\n');
      await Link('${root.path}/$_gtr/link.json').create(target.path);
      await expectLater(
        generator.buildCourseIntegrityManifest(root),
        throwsA(isA<ContentException>()),
      );
      await Link('${root.path}/$_gtr/link.json').delete();
      await _write(
        root,
        '$_gtr/.hidden.json',
        '{}\n',
      ); // yol politikası reddeder
      await expectLater(
        generator.buildCourseIntegrityManifest(root),
        throwsA(isA<ContentException>()),
      );
    },
  );

  test(
    'pubspec forms the check cannot read are problems, not silent passes',
    () async {
      for (final line in <String>[
        '    - "content/v1/old/"',
        '    - path: content/v1/old/',
        '    - ./content/v1/old/',
        '  assets: [content/v1/old/]',
      ]) {
        final root = await _root();
        await _write(
          root,
          'pubspec.yaml',
          'flutter:\n  assets:\n    - $_gtr/\n    - $_ear/\n    - $_voc/\n    - $_pno/\n$line\n',
        );
        final problems = await generator.pubspecContentProblems(root);
        expect(
          problems.join('\n'),
          contains('cannot read'),
          reason: 'okunamayan biçim: $line',
        );
      }
    },
  );

  test('comment lines mentioning content/v1 are ignored', () async {
    final root = await _root();
    await _write(
      root,
      'pubspec.yaml',
      'flutter:\n  assets:\n    # content/v1/old/ is not packaged\n    - $_gtr/\n    - $_ear/\n    - $_voc/\n    - $_pno/\n',
    );
    expect(await generator.pubspecContentProblems(root), isEmpty);
  });

  test(
    'fixture: gtr, ear, voc and pno files are members, an unpackaged folder is not',
    () async {
      final root = await _root();
      final paths = await _manifestPaths(root);
      expect(
        paths,
        containsAll(<String>[
          '$_gtr/g1.json',
          '$_gtr/g2.json',
          '$_ear/e1.json',
          '$_voc/v1.json',
          '$_pno/p1.json',
        ]),
      );
      expect(paths.where((p) => p.contains('/old/')), isEmpty);
      expect(paths.length, 1 + 5); // 1 yazılı kurs (gitar) + 5 paketli dosya
    },
  );

  test('changing one packaged byte makes the manifest stale', () async {
    final root = await _root();
    await File(
      '${root.path}/assets/motion_content/manifest.json',
    ).create(recursive: true);
    await File(
      '${root.path}/assets/motion_content/manifest.json',
    ).writeAsBytes(await generator.buildCourseIntegrityManifest(root));
    expect(await generator.courseIntegrityManifestIsCurrent(root), isTrue);
    await _write(root, '$_gtr/g1.json', '{"g":9}\n'); // aynı boy, başka bayt
    expect(await generator.courseIntegrityManifestIsCurrent(root), isFalse);
  });

  test('a new unlisted packaged file makes the manifest stale', () async {
    final root = await _root();
    await File(
      '${root.path}/assets/motion_content/manifest.json',
    ).create(recursive: true);
    await File(
      '${root.path}/assets/motion_content/manifest.json',
    ).writeAsBytes(await generator.buildCourseIntegrityManifest(root));
    await _write(root, '$_ear/e2.json', '{"e":2}\n');
    expect(await generator.courseIntegrityManifestIsCurrent(root), isFalse);
  });

  test(
    'pubspec and membership agree in the fixture and in the real tree',
    () async {
      expect(await generator.pubspecContentProblems(await _root()), isEmpty);
      expect(
        await generator.pubspecContentProblems(Directory.current),
        isEmpty,
      );
    },
  );

  test(
    'pubspec entry for an unreviewed content/v1 directory is a problem',
    () async {
      final root = await _root();
      await _write(root, 'content/v1/new/n.json', '{}\n');
      await _write(
        root,
        'pubspec.yaml',
        'flutter:\n  assets:\n    - $_gtr/\n    - $_ear/\n    - $_voc/\n    - $_pno/\n    - content/v1/new/\n',
      );
      final problems = await generator.pubspecContentProblems(root);
      expect(problems.join('\n'), contains('content/v1/new/'));
    },
  );

  test('membership directory missing from pubspec is a problem', () async {
    final root = await _root();
    await _write(root, 'pubspec.yaml', 'flutter:\n  assets:\n    - $_gtr/\n');
    final problems = await generator.pubspecContentProblems(root);
    expect(problems.join('\n'), contains(_ear));
  });

  test(
    'pubspec entry whose directory is missing on disk is a problem and build refuses',
    () async {
      final root = await _root();
      await Directory('${root.path}/$_ear').delete(recursive: true);
      final problems = await generator.pubspecContentProblems(root);
      expect(problems.join('\n'), contains(_ear));
      await expectLater(
        generator.buildCourseIntegrityManifest(root),
        throwsA(isA<StateError>()),
      );
    },
  );

  test(
    'pubspec without any content/v1 entry is a problem (fail-closed)',
    () async {
      final root = await _root();
      await _write(
        root,
        'pubspec.yaml',
        'flutter:\n  assets:\n    - assets/l10n/\n',
      );
      expect(await generator.pubspecContentProblems(root), isNotEmpty);
    },
  );

  test('missing pubspec is a problem, not a pass', () async {
    final root = await _root(pubspec: false);
    expect(await generator.pubspecContentProblems(root), isNotEmpty);
  });
}
