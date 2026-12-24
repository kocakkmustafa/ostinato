// OST-044 (C), H-28 add-on A: the production start-up wiring retries a
// restriction marker that account deletion could not write. The real
// `initializeMotionAccount` runs with Core's runtime on a stub HTTP client;
// nothing reaches a network.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/age_gate_store.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/parental_consent/consent_token_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _marker = '{"schemaVersion":1,"blocked":true}';
final _token = 'a' * 43;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('ostinato_ost044c_'));
  tearDown(() => root.deleteSync(recursive: true));

  Future<void> start() async {
    final client = SupabaseClient(
      'https://motion.example.invalid',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((_) async => http.Response('{}', 200)),
    );
    final (_, connection) = await initializeMotionAccount(
      supportDirectory: root,
      startRuntime:
          ({
            required Future<void> Function(String userId) onDeletedAccount,
            required Future<Iterable<String>> Function() localAccountIds,
            required MotionMembershipCache membershipCache,
          }) async => MotionAccountRuntime.forTesting(
            client: client,
            app: MotionApp.ostinato,
            onDeletedAccount: onDeletedAccount,
            localAccountIds: localAccountIds,
            membershipCache: membershipCache,
          ),
    );
    connection.disposeBinding!();
    await client.dispose();
  }

  File ageGate() => File('${root.path}/ostinato.age_gate.v1.json');
  File token() => File('${root.path}/ostinato.parental_consent_token.v1.json');

  test(
    'start-up turns a leftover restricted age file into the canonical marker',
    () async {
      ageGate().writeAsStringSync('{"schemaVersion":1,"blocked":true,"age":9}');
      await start();
      expect(ageGate().readAsStringSync(), _marker);
    },
  );

  test(
    'start-up turns a kept denied token into the marker and drops the token',
    () async {
      final store = ConsentTokenStore(directory: root, generate: () => _token);
      await store.readOrCreate();
      await store.markDenied();
      expect(ageGate().existsSync(), isFalse);
      await start();
      expect(ageGate().readAsStringSync(), _marker);
      expect(token().existsSync(), isFalse);
      expect(await AgeGateStore(directory: root).read(), isTrue);
    },
  );

  test('start-up takes what an older build left out of the backup', () async {
    const copy = 'v1_practice_progress.v1.json.corrupt-2026-12-03';
    const profile = 'setup_profile.v1.json';
    File('${root.path}/$copy').writeAsStringSync('{ broken');
    File('${root.path}/$profile').writeAsStringSync('{}');
    File('${root.path}/$profile.tmp').writeAsStringSync('{');
    await start();
    String moved(String path) =>
        File('${root.path}/device_only/$path').readAsStringSync();
    expect(moved('damaged/local/$copy'), '{ broken');
    expect(moved(profile), '{}');
    for (final old in [copy, profile, '$profile.tmp']) {
      expect(File('${root.path}/$old').existsSync(), isFalse, reason: old);
    }
  });

  test('start-up never invents a marker', () async {
    await start();
    expect(ageGate().existsSync(), isFalse);
  });
}
