// OST-155: ask once more before forgetting a remembered member.
// A read that starts with an expired access token can be refused (401) or
// fail verification although the member is real, because the session refresh
// lands inside that same read. Through the production functions
// (`paidAccessFromRemembered` wrapping `ostinatoHasPaidAccess`) and the real
// pinned client, a token with a real `exp`, and a fake HTTP server.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/ostinato_paid_access.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _a = '11111111-1111-1111-1111-111111111111';
const _b = '22222222-2222-2222-2222-222222222222';
const _json = {'content-type': 'application/json'};

String _jwt(String id, DateTime exp, String tag) {
  String part(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${part({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${part({'sub': id, 'exp': exp.millisecondsSinceEpoch ~/ 1000, 'tag': tag})}.sig';
}

Map<String, Object?> _session(String id, String token) => {
  'access_token': token,
  'token_type': 'bearer',
  'expires_in': 3600,
  'refresh_token': 'refresh-1',
  'user': {
    'id': id,
    'aud': 'authenticated',
    'created_at': '2026-09-24T00:00:00Z',
    'app_metadata': <String, dynamic>{},
  },
};

class _Account extends MotionAccountClient {
  _Account({required super.supabase, required super.membershipCache})
    : super(
        app: MotionApp.ostinato,
        emailRedirectTo: 'com.yulalab.ostinato://auth/callback',
      );
  int clears = 0;

  @override
  Future<void> clearMembershipCache() {
    clears++;
    return super.clearMembershipCache();
  }
}

class _Rig {
  late final SupabaseClient client;
  late final _Account account;
  DateTime now = DateTime.now();
  final valid = _jwt(_a, DateTime.now().add(const Duration(hours: 1)), 'valid');
  final expired = _jwt(
    _a,
    DateTime.now().subtract(const Duration(minutes: 10)),
    'expired',
  );
  final fresh = _jwt(_a, DateTime.now().add(const Duration(hours: 2)), 'fresh');

  /// Answers one membership call: (bearer token, 1-based call number).
  late http.Response Function(String bearer, int call) answer;
  int calls = 0;

  http.Response ok() => http.Response(
    jsonEncode({'active': true, 'anyActive': true}),
    200,
    headers: _json,
  );
  http.Response status(int s) =>
      http.Response(jsonEncode({'error': 'x'}), s, headers: _json);

  Future<void> start() async {
    answer = (_, _) => ok();
    client = SupabaseClient(
      'https://motion.example.invalid',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        if (request.url.path.contains('/auth/v1/token')) {
          return http.Response(
            jsonEncode(_session(_a, fresh)),
            200,
            headers: _json,
          );
        }
        calls++;
        return answer(request.headers['Authorization'] ?? '', calls);
      }),
    );
    await client.auth.setInitialSession(jsonEncode(_session(_a, valid)));
    account = _Account(
      supabase: client,
      membershipCache: MotionMembershipCache(clock: () => now),
    );
  }

  Future<bool> hasPaidAccess() => paidAccessFromRemembered(
    account,
    salesAvailable: true,
    otherwise: () => ostinatoHasPaidAccess(account, salesAvailable: true),
  );

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  /// A confirmed member, then the same account's session past its `exp`.
  Future<void> memberThenExpired() async {
    expect(await hasPaidAccess(), isTrue);
    await settle();
    now = now.add(const Duration(minutes: 70));
    await client.auth.setInitialSession(jsonEncode(_session(_a, expired)));
    calls = 0;
  }

  Future<bool> kept() async =>
      (await account.cachedMembershipStatus())?.active == true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final staleAnswers401 in [true, false]) {
    test('a. expired token, healthy server (stale read '
        '${staleAnswers401 ? 'answered 401' : 'answered 200, session changed'}'
        '): the remembered member stays, a later 429 gives true', () async {
      final rig = _Rig();
      await rig.start();
      rig.answer = (bearer, _) => bearer == 'Bearer ${rig.expired}'
          ? (staleAnswers401 ? rig.status(401) : rig.ok())
          : rig.ok();
      await rig.memberThenExpired();
      expect(await rig.hasPaidAccess(), isTrue);
      await rig.settle();
      expect(rig.account.clears, 0);
      rig.answer = (_, _) => rig.status(429);
      expect(await rig.hasPaidAccess(), isTrue);
    });
  }

  for (final status in [403, 401]) {
    test('b. a real refusal ($status, token not expired) twice forgets the '
        'remembered member', () async {
      final rig = _Rig();
      await rig.start();
      expect(await rig.hasPaidAccess(), isTrue);
      await rig.settle();
      rig.now = rig.now.add(const Duration(minutes: 11));
      rig.answer = (_, _) => rig.status(status);
      expect(await rig.hasPaidAccess(), isTrue, reason: 'opens at once');
      await rig.settle();
      expect(rig.account.clears, 1);
      expect(await rig.kept(), isFalse);
      // O2-059: a refused question is not a "no"; nothing opens.
      await expectLater(
        rig.hasPaidAccess(),
        throwsA(isA<MembershipNotChecked>()),
      );
    });
  }

  test(
    'c. a refusal, then an outage on the retry: the answer stands',
    () async {
      final rig = _Rig();
      await rig.start();
      expect(await rig.hasPaidAccess(), isTrue);
      await rig.settle();
      rig.now = rig.now.add(const Duration(minutes: 11));
      rig.answer = (_, call) => call == 1 ? rig.status(403) : rig.status(429);
      rig.calls = 0;
      expect(await rig.hasPaidAccess(), isTrue);
      await rig.settle();
      expect(rig.account.clears, 0);
      expect(await rig.kept(), isTrue);
    },
  );

  test('d. the account changes before the retry: nothing is cleared, '
      'nothing of the old account is served', () async {
    final rig = _Rig();
    await rig.start();
    expect(await rig.hasPaidAccess(), isTrue);
    await rig.settle();
    rig.now = rig.now.add(const Duration(minutes: 11));
    rig.calls = 0;
    rig.answer = (_, call) {
      if (call == 2) {
        // The second ask: another account is signed in by then.
        rig.client.auth.setInitialSession(
          jsonEncode(
            _session(_b, _jwt(_b, rig.now.add(const Duration(hours: 1)), 'b')),
          ),
        );
      }
      return rig.status(403);
    };
    expect(await rig.hasPaidAccess(), isTrue);
    await rig.settle();
    expect(rig.account.clears, 0);
    // B inherits nothing, and the refused question is not a "no" (O2-059).
    await expectLater(
      rig.hasPaidAccess(),
      throwsA(isA<MembershipNotChecked>()),
    );
  });
}
