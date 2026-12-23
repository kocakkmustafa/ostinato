// OST-155: a transient membership failure (429, network) must not lock a
// member who the server already confirmed active. Core's opt-in
// MotionMembershipCache (wired in motion_account_bootstrap.dart) keeps the
// last verified ACTIVE answer of the same account for the offline grace; this
// test pins that behaviour through the real client with a fake HTTP server.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/ostinato_paid_access.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _a = '11111111-1111-1111-1111-111111111111';
const _b = '22222222-2222-2222-2222-222222222222';

String _session(String id) => jsonEncode({
  'access_token': 'local-test-token',
  'token_type': 'bearer',
  'user': {
    'id': id,
    'aud': 'authenticated',
    'created_at': '2026-09-24T00:00:00Z',
    'app_metadata': <String, dynamic>{},
  },
});

class _Rig {
  _Rig._(this.client, this.account, this.cache, this.time);

  final SupabaseClient client;
  final MotionAccountClient account;
  final MotionMembershipCache cache;
  final _Time time;
  // What the fake server answers next: a status and a JSON body.
  int status = 200;
  Object body = {'active': true, 'anyActive': true};
  int calls = 0;
  // When set, the fake server throws this instead of answering.
  Object? failure;

  static Future<_Rig> make({String? user = _a}) async {
    final time = _Time();
    late _Rig rig;
    final client = SupabaseClient(
      'https://motion.example.invalid',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        rig.calls++;
        final failure = rig.failure;
        if (failure != null) throw failure;
        return http.Response(
          jsonEncode(rig.body),
          rig.status,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    if (user != null) await client.auth.setInitialSession(_session(user));
    final cache = MotionMembershipCache(clock: () => time.now);
    final account = MotionAccountClient(
      supabase: client,
      app: MotionApp.ostinato,
      emailRedirectTo: 'com.yulalab.ostinato://auth/callback',
      membershipCache: cache,
    );
    rig = _Rig._(client, account, cache, time);
    return rig;
  }

  Future<bool> access() => ostinatoHasPaidAccess(account, salesAvailable: true);

  /// O2-059: neither yes nor no; nothing paid opens.
  Future<void> expectNotChecked({String? reason}) => expectLater(
    access(),
    throwsA(isA<MembershipNotChecked>()),
    reason: reason,
  );
}

class _Time {
  DateTime now = DateTime(2026, 12, 16, 12);
  void advance(Duration d) => now = now.add(d);
  void rewind(Duration d) => now = now.subtract(d);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('429 after a confirmed active answer keeps the member', () async {
    final rig = await _Rig.make();
    expect(await rig.access(), isTrue);
    rig.time.advance(const Duration(minutes: 11)); // past the fresh TTL
    rig
      ..status = 429
      ..body = {'error': 'rate_limited'};
    expect(await rig.access(), isTrue);
    expect(rig.calls, 2, reason: 'the server was asked again and said 429');
  });

  test('429 with no earlier confirmed answer: could not be checked', () async {
    final rig = await _Rig.make();
    rig.status = 429;
    await rig.expectNotChecked();
  });

  test('a real "not active" is false and forgets the member', () async {
    final rig = await _Rig.make();
    expect(await rig.access(), isTrue);
    rig.time.advance(const Duration(minutes: 11));
    rig.body = {'active': false, 'anyActive': false};
    expect(await rig.access(), isFalse);
    rig.time.advance(const Duration(minutes: 11));
    rig
      ..status = 429
      ..body = {};
    await rig.expectNotChecked();
  });

  test('another user never inherits; sign-out clears', () async {
    final rig = await _Rig.make();
    expect(await rig.access(), isTrue);
    await rig.client.auth.setInitialSession(_session(_b));
    rig.time.advance(const Duration(minutes: 11));
    rig.status = 429;
    await rig.expectNotChecked();
    await rig.client.auth.setInitialSession(_session(_a));
    await rig.cache.clear(); // what core does on sign-out
    await rig.expectNotChecked();
  });

  test(
    'after the grace period a transient failure: could not be checked',
    () async {
      final rig = await _Rig.make();
      expect(await rig.access(), isTrue);
      rig.status = 503;
      rig.time.advance(
        motionMembershipOfflineGrace - const Duration(minutes: 1),
      );
      expect(await rig.access(), isTrue);
      rig.time.advance(const Duration(minutes: 2));
      await rig.expectNotChecked();
    },
  );

  test('a definite 401/403 never opens, even for a known member', () async {
    for (final status in [401, 403]) {
      final rig = await _Rig.make();
      expect(await rig.access(), isTrue);
      rig.time.advance(const Duration(minutes: 11));
      rig.status = status;
      await rig.expectNotChecked(reason: 'HTTP $status');
    }
  });

  test(
    'a device clock moved back before the kept answer: not checked',
    () async {
      final rig = await _Rig.make();
      expect(await rig.access(), isTrue);
      // One minute back, far inside the 7-day grace: only the "kept answer is
      // from the future of this clock" bound can refuse here, not the age bound.
      rig.time.rewind(const Duration(minutes: 1));
      rig
        ..status = 429
        ..body = {'error': 'rate_limited'};
      await rig.expectNotChecked();
      expect(rig.calls, 2, reason: 'the server was asked again and said 429');
    },
  );

  group('other outages keep a confirmed member', () {
    final outages = <String, void Function(_Rig)>{
      'network error': (r) => r.failure = const SocketException('offline'),
      'timeout': (r) => r.failure = TimeoutException('too slow'),
      'HTTP 500': (r) => r.status = 500,
    };
    outages.forEach((name, apply) {
      test(name, () async {
        final rig = await _Rig.make();
        expect(await rig.access(), isTrue);
        rig.time.advance(const Duration(minutes: 11));
        apply(rig);
        expect(await rig.access(), isTrue);
        expect(rig.calls, 2);
      });
    });
  });
}
