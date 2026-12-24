import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';

/// The real files; counts the lesson reads and fails the third on request.
final class _CountingBundle extends CachingAssetBundle {
  final reads = <String>[];
  bool broken = false;

  @override
  Future<ByteData> load(String key) async {
    if (key.startsWith('content/v1/')) {
      reads.add(key);
      if (broken && reads.length == 3) throw StateError('unreadable: $key');
    }
    return rootBundle.load(key);
  }

  int of(String course) =>
      reads.where((k) => k.startsWith('content/v1/$course/')).length;
}

/// O2-113: the stage, the library, the course list and the sync all ask for
/// the catalog; its files are read and decoded once.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a second load of a course reads no file', () async {
    final bundle = _CountingBundle();
    final first = await V1CourseCatalog.load(bundle: bundle);
    expect(bundle.of('gtr'), first.lessons.length);
    bundle.reads.clear();
    expect(await V1CourseCatalog.load(bundle: bundle), same(first));
    expect(bundle.reads, isEmpty);
  });

  test('another course is read by itself and keeps its own lessons', () async {
    final bundle = _CountingBundle();
    final gtr = await V1CourseCatalog.load(bundle: bundle);
    bundle.reads.clear();
    final ear = await V1CourseCatalog.load(bundle: bundle, course: 'ear');
    expect(ear.course, 'ear');
    expect(ear.lessons.every((l) => l.id.startsWith('ear-')), isTrue);
    expect(bundle.of('ear'), ear.lessons.length);
    expect(bundle.of('gtr'), 0);
    expect(await V1CourseCatalog.load(bundle: bundle), same(gtr));
    final again = await V1CourseCatalog.load(bundle: bundle, course: 'ear');
    expect(again, same(ear));
  });

  test('another bundle never gets the catalog of the first', () async {
    final one = _CountingBundle();
    final two = _CountingBundle();
    final first = await V1CourseCatalog.load(bundle: one, course: 'ear');
    final second = await V1CourseCatalog.load(bundle: two, course: 'ear');
    expect(second, isNot(same(first)));
    expect(two.of('ear'), second.lessons.length);
  });

  test('a failed read is not kept: the retry reads all files again', () async {
    final bundle = _CountingBundle()..broken = true;
    await expectLater(
      V1CourseCatalog.load(bundle: bundle, course: 'ear'),
      throwsA(isA<StateError>()),
    );
    expect(bundle.reads, hasLength(3));
    bundle
      ..broken = false
      ..reads.clear();
    final ear = await V1CourseCatalog.load(bundle: bundle, course: 'ear');
    expect(bundle.of('ear'), ear.lessons.length);
  });

  test('two first loads side by side end with the same catalog', () async {
    final bundle = _CountingBundle();
    final both = await Future.wait([
      V1CourseCatalog.load(bundle: bundle, course: 'ear'),
      V1CourseCatalog.load(bundle: bundle, course: 'ear'),
    ]);
    expect(both.first, same(both.last));
  });
}
