import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_content/motion_content.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';

/// YENİ-24 dilim 2: the bundled catalogs read every lesson through the Core
/// envelope ([V1Lesson.decode]), so the strict Core decoder guards the files
/// the app ships. A duplicate key, silently resolved by `jsonDecode`, fails
/// the load.
const _target = 'content/v1/gtr/gtr-s1-m02-02.json';

/// The real bundle, with one lesson file given a duplicate `minutes` key.
final class _DuplicateKeyBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key != _target) return rootBundle.load(key);
    final text = utf8.decode(Uint8List.sublistView(await rootBundle.load(key)));
    return ByteData.sublistView(
      Uint8List.fromList(utf8.encode(text.replaceFirst('{', '{"minutes": 5,'))),
    );
  }
}

final Matcher _duplicateKey = throwsA(
  isA<ContentException>().having(
    (e) => e.error.code,
    'code',
    ContentErrorCode.duplicateJsonKey,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('course catalog loads the bundled lessons', () async {
    final catalog = await V1CourseCatalog.load();
    expect(catalog.lessons, isNotEmpty);
  });

  test('course catalog rejects a duplicate JSON key', () {
    expect(V1CourseCatalog.load(bundle: _DuplicateKeyBundle()), _duplicateKey);
  });

  test('practice catalog rejects a duplicate JSON key', () {
    expect(
      V1PracticeCatalog.load(bundle: _DuplicateKeyBundle()),
      _duplicateKey,
    );
  });
}
