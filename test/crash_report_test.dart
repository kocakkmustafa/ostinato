import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/crash_report/crash_report.dart';

final class _FakeSender implements CrashReportSender {
  final List<({Uri endpoint, String body})> sent = [];
  @override
  Future<void> send(
    Uri endpoint,
    Map<String, String> headers,
    String body,
  ) async {
    sent.add((endpoint: endpoint, body: body));
  }
}

final class _Consent implements CrashReportConsent {
  _Consent(this.value);
  final bool value;
  @override
  Future<bool> granted() async => value;
}

final class SecretFormatException implements Exception {
  SecretFormatException(this.message);
  final String message;
}

final _token = 'a1b2c3d4' * 4;
final _home =
    '/'
    'Us'
    'ers';
final _mail =
    'ada'
    '@'
    'example'
    '.com';
final _jwt =
    'ey'
    'Jh'
    'bGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9abcdef';
final _stack =
    '''
#0      PracticeController.start (package:ostinato/app/practice/practice_controller.dart:42:7)
#1      _rootRun (dart:async/zone.dart:1399:13)
#2      Widget.build (package:flutter/src/widgets/framework.dart:100:5)
#3      Recorder.save (file://$_home/$_mail/Documents/take_01.wav:3:1)
#4      Sync.run (package:ostinato/app/sync/sync_client.dart:7:3)
''';

CrashReporter _reporter(
  _FakeSender sender, {
  bool consent = true,
  bool restricted = false,
}) => CrashReporter(
  consent: _Consent(consent),
  isRestricted: () async => restricted,
  sender: sender,
  endpoint: Uri.parse('https://example.invalid/functions/v1/motion-observe'),
  appVersion: '2.0.0',
  platform: 'ios',
  deviceToken: _token,
);

void main() {
  test('rıza kapalı: kasıtlı hata ağa 0 istek gönderir', () async {
    final sender = _FakeSender();
    await _reporter(
      sender,
      consent: false,
    ).report(StateError('boom'), StackTrace.fromString(_stack));
    expect(sender.sent, isEmpty);
  });

  test(
    'kısıtlı hesap (13 yaş altı / veli onayı bekleyen): gönderim 0',
    () async {
      final sender = _FakeSender();
      await _reporter(
        sender,
        restricted: true,
      ).report(StateError('boom'), StackTrace.fromString(_stack));
      expect(sender.sent, isEmpty);
    },
  );

  test('kısıtlılık okunamazsa gönderim 0 (kapalı-başarısız)', () async {
    final sender = _FakeSender();
    final reporter = CrashReporter(
      consent: _Consent(true),
      isRestricted: () async => throw StateError('read'),
      sender: sender,
      endpoint: Uri.parse('https://example.invalid/x'),
      appVersion: '2.0.0',
      platform: 'ios',
      deviceToken: _token,
    );
    await reporter.report(StateError('x'), StackTrace.fromString(_stack));
    expect(sender.sent, isEmpty);
  });

  test('kasıtlı hata: doğru gövdeyle tam 1 istek', () async {
    final sender = _FakeSender();
    await _reporter(
      sender,
    ).report(StateError('boom'), StackTrace.fromString(_stack));
    expect(sender.sent, hasLength(1));
    final body = jsonDecode(sender.sent.single.body) as Map<String, dynamic>;
    expect(body.keys.toSet(), {
      'deviceToken',
      'appId',
      'appVersion',
      'platform',
      'kind',
      'permission',
      'errorClass',
      'frames',
    });
    expect(body['kind'], 'crash');
    expect(body['appId'], 'ostinato');
    expect(body['errorClass'], 'StateError');
    expect(body['deviceToken'], _token);
    expect(body['frames'], [
      {
        'file': 'package:ostinato/app/practice/practice_controller.dart',
        'line': 42,
        'fn': 'PracticeController.start',
      },
      {
        'file': 'package:ostinato/app/sync/sync_client.dart',
        'line': 7,
        'fn': 'Sync.run',
      },
    ]);
  });

  test(
    'süzgeç kişisel veriyi siler: e-posta, yol, dosya adı, kullanıcı kimliği, jeton yok',
    () async {
      final sender = _FakeSender();
      final stack = StackTrace.fromString('''
#0      load_$_mail (package:ostinato/app/a.dart:1:1)
#1      fetch (package:ostinato/app/user_11111111-1111-4111-8111-111111111111.dart:2:2)
#2      go_$_jwt (package:ostinato/app/b.dart:3:3)
#3      ok (package:ostinato/app/c.dart:4:4)
#4      rec (file://$_home/ada/Library/take_01.wav:5:5)
''');
      await _reporter(sender).report(
        SecretFormatException('$_mail token=$_jwt $_home/ada/take.wav'),
        stack,
      );
      final raw = sender.sent.single.body;
      for (final leak in [
        'ada',
        '@',
        'example',
        'ey'
            'J',
        _home,
        '.wav',
        'take_01',
        '1111-4111',
        'token=',
        'file://',
      ]) {
        expect(raw.contains(leak), isFalse, reason: leak);
      }
      final body = jsonDecode(raw) as Map<String, dynamic>;
      expect(body['errorClass'], 'SecretFormatException');
      expect((body['frames'] as List).single, {
        'file': 'package:ostinato/app/c.dart',
        'line': 4,
        'fn': 'ok',
      });
    },
  );

  test(
    'ses/kişisel veri yok: ileti metni ve ham yığın gövdede bulunmaz',
    () async {
      final sender = _FakeSender();
      await _reporter(sender).report(
        StateError(
          'ses kaydı /va'
          'r/mobile/take_02.wav $_mail',
        ),
        StackTrace.fromString(_stack),
      );
      final raw = sender.sent.single.body;
      expect(raw.contains('ses kaydı'), isFalse);
      expect(raw.contains('.wav'), isFalse);
      expect(raw.contains('example.com'), isFalse);
      expect(raw.contains('dart:async'), isFalse);
      expect(raw.contains('package:flutter'), isFalse);
      expect(raw.contains('message'), isFalse);
    },
  );

  test(
    'FlutterError.onError ve PlatformDispatcher.onError kancaları rıza varken 1 istek yollar',
    () async {
      final sender = _FakeSender();
      final reporter = _reporter(sender);
      final savedFlutter = FlutterError.onError;
      final savedDispatcher = PlatformDispatcher.instance.onError;
      var previousCalls = 0;
      FlutterError.onError = (_) => previousCalls++;
      final restore = reporter.install();
      FlutterError.onError!(
        FlutterErrorDetails(
          exception: StateError('a'),
          stack: StackTrace.fromString(_stack),
        ),
      );
      PlatformDispatcher.instance.onError!(
        StateError('b'),
        StackTrace.fromString(_stack),
      );
      await Future<void>.delayed(Duration.zero);
      expect(sender.sent, hasLength(2));
      expect(previousCalls, 1, reason: 'önceki işleyici korunur');
      restore();
      FlutterError.onError = savedFlutter;
      PlatformDispatcher.instance.onError = savedDispatcher;
    },
  );

  test('açılış hatası kancası: rıza kapalıyken 0, açıkken 1 istek', () async {
    final off = _FakeSender();
    await _reporter(
      off,
      consent: false,
    ).reportStartupFailure(StateError('x'), StackTrace.fromString(_stack));
    expect(off.sent, isEmpty);
    final on = _FakeSender();
    await _reporter(
      on,
    ).reportStartupFailure(StateError('x'), StackTrace.fromString(_stack));
    expect(on.sent, hasLength(1));
  });

  test('gönderici hata verirse yutulur ve hata döngüsü oluşmaz', () async {
    final reporter = CrashReporter(
      consent: _Consent(true),
      isRestricted: () async => false,
      sender: _ThrowingSender(),
      endpoint: Uri.parse('https://example.invalid/x'),
      appVersion: '2.0.0',
      platform: 'ios',
      deviceToken: _token,
    );
    await reporter.report(StateError('x'), StackTrace.fromString(_stack));
  });

  test('açılışta üst sınır: bir oturumda en çok 5 kayıt', () async {
    final sender = _FakeSender();
    final reporter = _reporter(sender);
    for (var i = 0; i < 9; i++) {
      await reporter.report(StateError('x'), StackTrace.fromString(_stack));
    }
    expect(sender.sent, hasLength(5));
  });
}

final class _ThrowingSender implements CrashReportSender {
  @override
  Future<void> send(Uri endpoint, Map<String, String> headers, String body) =>
      throw StateError('network');
}
