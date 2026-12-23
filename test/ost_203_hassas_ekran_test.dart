import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/parental_consent/consent_token_store.dart';
import 'package:ostinato/app/parental_consent/parental_consent_controller.dart';
import 'package:ostinato/app/parental_consent/parental_consent_page.dart';
import 'package:ostinato/app/sensitive_screen/sensitive_screen_guard.dart';

// OST-203: giriş/hesap/veli izni ekranlarında son uygulamalar görüntüsü ve
// arka plan maskesi. Dart tarafı yalnız SAYAÇLI bir bayrağı platform
// kanalına iletir; native taraf (Android/iOS) cihaz testidir (H1).

const _channel = MethodChannel('ostinato/sensitive_screen');

class _Calls {
  final log = <bool>[];
  Object? error;

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          expect(call.method, 'setActive');
          log.add(call.arguments as bool);
          final e = error;
          if (e != null) throw e;
          return null;
        });
  }

  void remove() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  }
}

class _Store implements ConsentTokenStorage {
  @override
  Future<String?> read() async => 'tok';
  @override
  Future<String> readOrCreate() async => 'tok';
  @override
  Future<String> renew() async => 'tok';
  @override
  Future<void> clear() async {}
  @override
  Future<void> markDenied() async {}
  @override
  Future<bool> started() async => true;
  @override
  Future<bool> deniedSeen() async => false;
}

class _Gateway implements ParentalConsentGateway {
  @override
  Future<MotionDeviceConsentStatus> request({
    required String deviceToken,
    required String parentEmail,
    required String locale,
  }) async =>
      const MotionDeviceConsentStatus(state: MotionParentalConsent.pending);

  @override
  Future<MotionDeviceConsentStatus> status(String deviceToken) async =>
      const MotionDeviceConsentStatus(state: MotionParentalConsent.none);

  @override
  Future<void> signUpUnderThirteen({
    required String email,
    required String password,
    required MotionAgeDeclaration age,
    required String deviceToken,
  }) async {}
}

Widget _app(Widget home) => MaterialApp(home: home);

Widget _guarded(String label) =>
    SensitiveScreenGuard(child: Scaffold(body: Text(label)));

void main() {
  late _Calls calls;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SensitiveScreen.debugReset();
    calls = _Calls()..install();
  });
  tearDown(() {
    calls.remove();
    expect(
      SensitiveScreen.activeCount,
      0,
      reason: 'dispose sonrası sayaç sızıntısı',
    );
  });

  testWidgets('hassas sayfa açılınca setActive(true), kapanınca TAM bir kez '
      'setActive(false)', (tester) async {
    await tester.pumpWidget(_app(_guarded('a')));
    await tester.pump();
    expect(calls.log, [true]);

    await tester.pumpWidget(_app(const SizedBox()));
    await tester.pump();
    expect(calls.log, [true, false]);
  });

  testWidgets('yığılı iki hassas rota: ikincisi kapanınca maske kalkmaz, '
      'ilk de kapanınca kalkar (sayaç)', (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: key, home: _guarded('birinci')),
    );
    await tester.pump();
    expect(calls.log, [true]);

    key.currentState!.push<void>(
      MaterialPageRoute<void>(builder: (_) => _guarded('ikinci')),
    );
    await tester.pumpAndSettle();
    expect(SensitiveScreen.activeCount, 2);
    expect(calls.log, [true], reason: '0→1 geçişinde bir kez');

    key.currentState!.pop();
    await tester.pumpAndSettle();
    expect(SensitiveScreen.activeCount, 1);
    expect(calls.log, [true], reason: 'ikinci kapandı, birinci hâlâ açık');

    await tester.pumpWidget(_app(const SizedBox()));
    await tester.pump();
    expect(calls.log, [true, false]);
  });

  testWidgets('hassas olmayan ekranda kanal hiç çağrılmaz', (tester) async {
    await tester.pumpWidget(_app(const Scaffold(body: Text('ana ekran'))));
    await tester.pumpAndSettle();
    expect(calls.log, isEmpty);
    expect(SensitiveScreen.activeCount, 0);
  });

  testWidgets('kanal MissingPluginException atarsa sayfa yine açılır', (
    tester,
  ) async {
    calls.error = MissingPluginException('yok');
    await tester.pumpWidget(_app(_guarded('açıldı')));
    await tester.pump();
    expect(find.text('açıldı'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('kanal PlatformException atarsa da sessiz', (tester) async {
    calls.error = PlatformException(code: 'x');
    await tester.pumpWidget(_app(_guarded('açıldı')));
    await tester.pump();
    expect(find.text('açıldı'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('semantik ağaç sarmalayıcılı = sarmalayıcısız', (tester) async {
    Widget body() =>
        const Scaffold(body: Column(children: [Text('Başlık'), TextField()]));
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(body()));
    final plain = tester.getSemantics(find.byType(Scaffold)).toStringDeep();
    final plainTexts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data)
        .toList();

    await tester.pumpWidget(_app(SensitiveScreenGuard(child: body())));
    final guarded = tester.getSemantics(find.byType(Scaffold)).toStringDeep();
    final guardedTexts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data)
        .toList();

    // Düğüm kimlikleri değişebilir; yapı ve etiketler aynı olmalı.
    String strip(String s) => s.replaceAll(RegExp(r'SemanticsNode#\d+'), 'N');
    expect(strip(guarded), strip(plain));
    expect(guardedTexts, plainTexts);
    handle.dispose();
  });

  testWidgets('VELİ İZNİ sayfası açılınca maske, kapanınca kalkar', (
    tester,
  ) async {
    final controller = ParentalConsentController(
      gateway: _Gateway(),
      tokenStore: _Store(),
      markBlocked: () async {},
      locale: 'en',
    );
    addTearDown(controller.dispose);
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        home: const Scaffold(body: Text('ana')),
      ),
    );
    expect(calls.log, isEmpty);

    key.currentState!.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ParentalConsentPage(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls.log, [true]);

    key.currentState!.pop();
    await tester.pumpAndSettle();
    expect(calls.log, [true, false]);
    expect(SensitiveScreen.activeCount, 0);
  });
}
