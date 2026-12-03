import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/build_guitar_integrity_manifest.dart' as generator;

// OST-087 (DEN-GV-17): paketlenen `content/v1/` dosyaları manifestte olmalı;
// "paketlenen = manifestli". Manifest AMACI: BOZULMA TESPİTİ (imzasız, aynı
// pakette); kilit atlatmaya karşı koruma DEĞİLDİR (docs/gates/content-manifest-risk.md).

const _gtr = 'content/v1/gtr';
const _ear = 'content/v1/ear';

Future<Directory> _root({bool pubspec = true}) async {
  final root = await Directory.systemTemp.createTemp('ostinato-packaging-');
  addTearDown(() => root.delete(recursive: true));
  for (final path in generator.courseIntegrityAssets.values) {
    await _write(root, path, '{"course":0}\n');
  }
  await _write(root, '$_gtr/g1.json', '{"g":1}\n');
  await _write(root, '$_gtr/g2.json', '{"g":2}\n');
  await _write(root, '$_ear/e1.json', '{"e":1}\n');
  await _write(root, 'content/v1/pno/p1.json', '{"p":1}\n'); // paketsiz
  await _write(root, 'content/v1/voc/v1.json', '{"v":1}\n'); // paketsiz
  if (pubspec) {
    await _write(
      root,
      'pubspec.yaml',
      'flutter:\n  assets:\n    - assets/l10n/\n    - $_gtr/\n    - $_ear/\n    - assets/motion_content/manifest.json\n',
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
  test('packaged directories are exactly gtr and ear, in reviewed order', () {
    expect(generator.packagedContentDirectories, <String>[_gtr, _ear]);
  });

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
        for (final dir in <String>[_gtr, _ear])
          for (final entity in Directory(dir).listSync())
            if (entity is File && !entity.path.endsWith('.DS_Store'))
              entity.path.replaceAll('\\', '/'),
      };
      expect(
        onDisk,
        hasLength(290),
        reason: 'gtr + ear paketlenen dosya sayısı',
      );
      expect(
        members.containsAll(onDisk),
        isTrue,
        reason:
            'manifest dışında paketlenen içerik: ${onDisk.difference(members)}',
      );
      expect(
        members.where(
          (p) =>
              p.startsWith('content/v1/pno') || p.startsWith('content/v1/voc'),
        ),
        isEmpty,
        reason: 'paketsiz pno/voc manifestte olmamalı',
      );
      expect(members.length, 5 + 290);
    },
  );

  test(
    'fixture: gtr and ear files are members, unpackaged pno/voc are not',
    () async {
      final root = await _root();
      final paths = await _manifestPaths(root);
      expect(
        paths,
        containsAll(<String>[
          '$_gtr/g1.json',
          '$_gtr/g2.json',
          '$_ear/e1.json',
        ]),
      );
      expect(
        paths.where((p) => p.contains('/pno/') || p.contains('/voc/')),
        isEmpty,
      );
      expect(paths.length, 5 + 3);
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
        'flutter:\n  assets:\n    - $_gtr/\n    - $_ear/\n    - content/v1/new/\n',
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
