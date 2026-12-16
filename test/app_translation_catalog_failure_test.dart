import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';

/// OST-102 (DEN-AE-06): a damaged catalog still falls back to the source
/// text, but the failure is counted and logged with a fixed code.
const _hi = Locale('hi');

String _id() => appMessageIds[('Language', 'Dil')]!;

String _catalog(Object? message, {String locale = 'hi'}) => jsonEncode({
  'schemaVersion': 1,
  'locale': locale,
  'messages': {_id(): message},
});

final class _Bundle extends CachingAssetBundle {
  _Bundle(this._load);

  final Future<String> Function(String key) _load;

  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(utf8.encode(await _load(key)));

  @override
  Future<String> loadString(String key, {bool cache = true}) => _load(key);
}

void main() {
  late List<String> logs;
  late DebugPrintCallback original;

  setUp(() {
    AppCatalogLoadDiagnostics.resetForTest();
    logs = [];
    original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => logs.add(message ?? '');
  });
  tearDown(() => debugPrint = original);

  Future<AppTranslations> load(Future<String> Function(String key) read) =>
      AppTranslationsDelegate(bundle: _Bundle(read)).load(_hi);

  void expectFailure(AppTranslations t, String code) {
    expect(t.messages, isEmpty, reason: 'the language still falls back');
    expect(AppCatalogLoadDiagnostics.failureCount, 1);
    expect(AppCatalogLoadDiagnostics.failuresByTag, {'hi': 1});
    expect(AppCatalogLoadDiagnostics.lastCodeByTag, {'hi': code});
    expect(logs, ['catalog_load: hi $code']);
  }

  test('one bad message drops the language and is counted', () async {
    final t = await load((_) async => _catalog('   '));
    expectFailure(t, 'invalid_catalog');
  });

  test('a changed placeholder contract is invalid_catalog', () async {
    final t = await load((_) async => _catalog('SECRET-ZEBRA {x}'));
    expectFailure(t, 'invalid_catalog');
    expect(logs.join(), isNot(contains('SECRET-ZEBRA')));
  });

  test('invalid JSON is bad_json and never logs the content', () async {
    final t = await load((_) async => '{"leak": SECRET-ZEBRA');
    expectFailure(t, 'bad_json');
    expect(logs.join(), isNot(contains('SECRET-ZEBRA')));
  });

  test('a missing asset is unreadable', () async {
    final t = await load((_) => Future.error(FlutterError('no asset')));
    expectFailure(t, 'unreadable');
  });

  testWidgets('a stalled read times out as timeout', (tester) async {
    final never = Completer<String>();
    final future = load((_) => never.future);
    await tester.pump(const Duration(seconds: 4));
    try {
      expectFailure(await future, 'timeout');
    } finally {
      // testWidgets verifies debugPrint is restored right after the body,
      // before tearDown runs, so hand it back here even when an expect fails.
      debugPrint = original;
    }
  });

  test('a valid catalog is not a failure and logs nothing', () async {
    final t = await load((_) async => _catalog('भाषा'));
    expect(t.messages, isNotEmpty);
    expect(AppCatalogLoadDiagnostics.failureCount, 0);
    expect(AppCatalogLoadDiagnostics.failuresByTag, isEmpty);
    expect(logs, isEmpty);
  });
}
