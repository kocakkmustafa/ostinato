// OST-083: Ostinato keeps the last server-verified membership answer on the
// device (Core's opt-in membership cache, DEN-KT-03). The file holds only the
// answer itself: account UUID, app name, the two membership flags and the time
// the server said it. No token, receipt, e-mail or secret.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/membership_record_store.dart';

const _alice = '11111111-1111-4111-8111-111111111111';
const _bob = '22222222-2222-4222-8222-222222222222';

MotionMembershipRecord _record({
  String user = _alice,
  bool active = true,
  bool anyActive = true,
  DateTime? at,
}) => MotionMembershipRecord(
  userId: user,
  app: 'ostinato',
  active: active,
  anyActive: anyActive,
  verifiedAt: at ?? DateTime.utc(2026, 12, 2, 9, 30),
);

void main() {
  late Directory dir;
  late OstinatoMembershipRecordStore store;
  File file() => File('${dir.path}/ostinato.membership.v1.json');

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ostinato-membership-');
    store = OstinatoMembershipRecordStore(directory: dir);
  });
  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('nothing on the device reads as no record', () async {
    expect(await store.read(), isNull);
  });

  test('a written record reads back unchanged', () async {
    final record = _record(at: DateTime.utc(2026, 12, 1, 8, 15, 30));
    await store.write(record);
    final back = await store.read();
    expect(back, isNotNull);
    expect(back!.userId, _alice);
    expect(back.app, 'ostinato');
    expect(back.active, isTrue);
    expect(back.anyActive, isTrue);
    expect(back.verifiedAt.toUtc(), record.verifiedAt.toUtc());
  });

  test('the next write replaces the record (one record at a time)', () async {
    await store.write(_record());
    await store.write(_record(user: _bob, active: false, anyActive: false));
    final back = await store.read();
    expect(back!.userId, _bob);
    expect(back.active, isFalse);
  });

  test('the file holds only the answer: no token, receipt or secret', () async {
    await store.write(_record());
    final json = jsonDecode(await file().readAsString());
    expect(json, isA<Map<String, dynamic>>());
    final top = json as Map<String, dynamic>;
    expect(top.keys.toSet(), {'schemaVersion', 'record'});
    expect(top['schemaVersion'], 1);
    final record = top['record'] as Map<String, dynamic>;
    expect(record.keys.toSet(), {
      'userId',
      'app',
      'active',
      'anyActive',
      'verifiedAt',
    });
  });

  test('a write leaves no temporary file behind', () async {
    await store.write(_record());
    final names = [
      for (final e in dir.listSync()) e.path.split(Platform.pathSeparator).last,
    ];
    expect(names, ['ostinato.membership.v1.json']);
  });

  test('clear removes the record and is harmless when there is none', () async {
    await store.clear();
    await store.write(_record());
    await store.clear();
    expect(await file().exists(), isFalse);
    expect(await store.read(), isNull);
    await store.clear();
  });

  group('a file that cannot be trusted is ignored', () {
    Future<void> put(String text) => file().writeAsString(text);

    test('not JSON', () async {
      await put('{ this is not json');
      expect(await store.read(), isNull);
    });

    test('empty file', () async {
      await put('');
      expect(await store.read(), isNull);
    });

    test('JSON that is not the expected shape', () async {
      await put('[1, 2, 3]');
      expect(await store.read(), isNull);
      await put(jsonEncode({'schemaVersion': 1}));
      expect(await store.read(), isNull);
      await put(jsonEncode({'schemaVersion': 1, 'record': 'yes'}));
      expect(await store.read(), isNull);
    });

    test('a schema version this build does not know', () async {
      final good = _record().toJson();
      await put(jsonEncode({'schemaVersion': 2, 'record': good}));
      expect(await store.read(), isNull);
    });

    test('a record with a wrong field type', () async {
      final bad = _record().toJson()..['active'] = 'true';
      await put(jsonEncode({'schemaVersion': 1, 'record': bad}));
      expect(await store.read(), isNull);
    });

    test('a directory where the file should be', () async {
      await file().create();
      await file().delete();
      await Directory(file().path).create();
      expect(await store.read(), isNull);
    });

    test('and the next write repairs it', () async {
      await put('garbage');
      await store.write(_record());
      expect((await store.read())!.userId, _alice);
    });
  });

  group('operations run in the order they were asked', () {
    test(
      'a write then a clear, not awaited in between, ends cleared',
      () async {
        final w = store.write(_record());
        final c = store.clear();
        await Future.wait([w, c]);
        expect(await store.read(), isNull);
      },
    );

    test('a clear then a write ends with the record', () async {
      await store.write(_record());
      final c = store.clear();
      final w = store.write(_record(user: _bob));
      await Future.wait([c, w]);
      expect((await store.read())!.userId, _bob);
    });

    test('a failed operation does not block the ones after it', () async {
      // A plain file stands where the store's directory should be.
      final sub = Directory('${dir.path}/sub');
      final blocker = File(sub.path)..writeAsStringSync('x');
      final s = OstinatoMembershipRecordStore(directory: sub);
      await expectLater(s.write(_record()), throwsA(isA<Object>()));
      blocker.deleteSync();
      await s.write(_record(user: _bob));
      expect((await s.read())!.userId, _bob);
    });
  });
}
