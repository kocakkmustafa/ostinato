import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/age_gate_store.dart';
import 'package:ostinato/app/crash_report/crash_report_restriction.dart';
import 'package:ostinato/app/parental_consent/consent_token_store.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ost007_'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('kısıtlı hesap: yetişkin cihaz kısıtlı değildir', () async {
    expect(await deviceIsRestricted(directory: dir), isFalse);
  });

  test(
    'kısıtlı hesap: 13 yaş altı işareti (AgeGateStore) kısıtlıdır',
    () async {
      await AgeGateStore(directory: dir).markBlocked();
      expect(await deviceIsRestricted(directory: dir), isTrue);
    },
  );

  test('kısıtlı hesap: veli onayı bekleyen cihaz kısıtlıdır', () async {
    await ConsentTokenStore(directory: dir).readOrCreate();
    expect(await deviceIsRestricted(directory: dir), isTrue);
  });
}
