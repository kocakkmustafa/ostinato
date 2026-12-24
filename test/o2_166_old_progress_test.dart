// O2-166: what a person has already done stays as it is when piano results are
// added, on the phone and in the account. The files, the merge (Rust) and the
// service's rules are the real ones; piano itself is not in the package.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/sync/progress_sync.dart';

import 'support/progress_sync_rig.dart';

const _pianoLesson = 'pno-s1-m02-02';
const _pianoTest = 'pno-s1-test';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadRustForSync);

  /// Guitar work from before: a lesson, a finished test and its parts.
  Future<void> oldWork(Phone phone) async {
    await phone.play(lesson1);
    await phone.play(lesson2, correct: 10);
    await phone.parts.record(testLesson, 0, passed: true, at: syncDay);
    await phone.parts.record(testLesson, 1, passed: true, at: syncDay);
    await phone.checks.record(
      testLesson,
      V1CheckEvidence.testPass,
      at: syncDay,
    );
  }

  Future<String> guitarOf(Phone phone) async => jsonEncode({
    'practice': {
      for (final e in (await phone.practice().load()).entries)
        if (e.key.startsWith('gtr-')) e.key: e.value.toJson(),
    },
    'checks': {
      for (final e in (await phone.checks.load()).entries)
        if (e.key.startsWith('gtr-'))
          e.key: [e.value.evidence.name, '${e.value.at}'],
    },
    'parts': {
      for (final e in (await phone.parts.load(testLesson)).entries)
        '${e.key}': e.value.toJson(),
    },
  });

  test('piano results leave the guitar results as they were', () async {
    final phone = Phone(FakeProgressService());
    await oldWork(phone);
    final before = await guitarOf(phone);
    await phone.play(_pianoLesson);
    await phone.parts.record(_pianoTest, 0, passed: true, at: syncDay);
    await phone.parts.record(_pianoTest, 1, passed: false, at: syncDay);
    expect(await guitarOf(phone), before);
    expect((await phone.practice().load())[_pianoLesson]!.passed, isTrue);
    expect(await phone.parts.load(_pianoTest), hasLength(2));
    expect((await phone.checks.load())[_pianoTest], isNull);
  });

  test('both travel to the next phone, and nothing is passed there '
      'that was not passed here', () async {
    final service = FakeProgressService();
    final a = Phone(service), b = Phone(service);
    await a.sync.setOn(true);
    await b.sync.setOn(true);
    await oldWork(a);
    await a.play(_pianoLesson);
    await a.parts.record(_pianoTest, 0, passed: true, at: syncDay);
    await a.sync.sync();
    await b.sync.sync();
    final there = await b.practice().load();
    expect(there.keys, unorderedEquals([lesson1, lesson2, _pianoLesson]));
    expect(there[lesson1]!.passed, isTrue);
    expect(there[_pianoLesson]!.passed, isTrue);
    expect((await b.checks.load()).keys, [testLesson]);
    expect((await b.parts.load(_pianoTest)).keys, [0]);
  });

  test('a piano test passed before its parts existed stays passed', () async {
    final service = FakeProgressService();
    final phone = Phone(service);
    await phone.sync.setOn(true);
    await phone.checks.record(
      _pianoTest,
      V1CheckEvidence.testPass,
      at: syncDay,
    );
    await phone.parts.record(_pianoTest, 0, passed: false, at: syncDay);
    await phone.sync.sync();
    expect(
      (await phone.checks.load())[_pianoTest]?.evidence,
      V1CheckEvidence.testPass,
    );
  });

  test('every packaged course whose tests have parts is known to the '
      'account merge', () {
    final packaged = RegExp(
      r'^\s+- content/v1/([a-z]{3})/\s*$',
      multiLine: true,
    ).allMatches(File('pubspec.yaml').readAsStringSync());
    final courses = {for (final m in packaged) m[1]!};
    expect(courses, containsAll(['gtr', 'ear']));
    expect(courses, isNot(contains('pno')), reason: 'piano stays closed');
    for (final course in courses) {
      final withParts = Directory('content/v1/$course')
          .listSync()
          .whereType<File>()
          .where((f) => f.readAsStringSync().contains('"sections"'));
      if (withParts.isEmpty) continue;
      expect(ProgressSync.coursesWithTests, contains(course));
    }
  });
}
