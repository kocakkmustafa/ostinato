// O2-116: a purchase check and the session it was started with. Core's own
// server adapter runs here; the store and the network are played.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/membership_purchase_hub.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/o2_059_rig.dart';

String _session(String id, [int turn = 1]) {
  final session = jsonDecode(sessionOf(id)) as Map<String, dynamic>;
  session['access_token'] = 'local $id $turn';
  return jsonEncode(session);
}

class _Account extends FakeAccount {
  _Account(super.client);
  int dropped = 0;

  @override
  void invalidateMembershipCache() => dropped++;
}

typedef _Reply = ({int status, Map<String, Object?> body});

/// A request of the test itself, see `settled`.
const _marker = 'test-marker';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SupabaseClient client;
  late _Account account;
  late FakeStore store;
  late MembershipPurchaseHub hub;
  late List<MembershipPurchaseOutcome> seen;

  /// The requests in order, and the replies they wait for.
  late List<String> tokens;
  late List<Completer<_Reply>> replies;
  var opened = 0;

  setUp(() async {
    tokens = [];
    replies = [];
    opened = 0;
    client = SupabaseClient(
      'https://motion.example.invalid',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith(_marker)) {
          return http.Response(
            '{}',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        tokens.add(
          request.headers.entries
              .firstWhere((e) => e.key.toLowerCase() == 'authorization')
              .value
              .replaceFirst('Bearer local ', ''),
        );
        final reply = Completer<_Reply>();
        replies.add(reply);
        final (:status, :body) = await reply.future;
        return http.Response(
          jsonEncode(body),
          status,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    await client.auth.setInitialSession(_session(alice));
    account = _Account(client);
    store = FakeStore();
    hub = MembershipPurchaseHub(
      account: account,
      store: store,
      server: SupabasePurchaseServerAdapter(client),
      onOpened: () => opened++,
    )..start();
    seen = [];
    hub.outcomes.listen(seen.add);
  });

  tearDown(() async {
    hub.dispose();
    await client.dispose();
    await store.controller.close();
  });

  /// Every body is written and read in the client's second isolate, one after
  /// the other. Turns of this event queue do not wait for it on a slow machine;
  /// an own request that stands behind the others there does. Twice, because an
  /// answer can start the next question.
  Future<void> settled() async {
    for (var i = 0; i < 2; i++) {
      await pumpEventQueue();
      await client.functions.invoke(_marker, body: const {});
    }
    await pumpEventQueue();
  }

  Future<void> deliver(StorePurchaseUpdate update) async {
    store.controller.add(update);
    await settled();
  }

  _Reply right(String user) => (
    status: 200,
    body: {
      'userId': user,
      'productId': monthly,
      'appId': 'ostinato',
      'state': 'active',
      'expiresAt': '2100-01-01T00:00:00Z',
      'lastVerifiedAt': DateTime.now().toUtc().toIso8601String(),
    },
  );
  const refused = (status: 403, body: <String, Object?>{'error': 'no'});

  Future<void> reply(int index, _Reply reply) async {
    replies[index].complete(reply);
    await settled();
  }

  Future<void> signIn(String user, [int turn = 1]) =>
      client.auth.setInitialSession(_session(user, turn));

  test('a check runs only for the account it was started for', () async {
    await deliver(event(StorePurchaseKind.purchased));
    await deliver(event(StorePurchaseKind.purchased, handle: 'local-2'));
    expect(tokens, ['$alice 1'], reason: 'one check at a time');

    await signIn(bob);
    await reply(0, right(alice));
    for (final waiting in replies.skip(1)) {
      waiting.complete(refused);
    }
    await settled();
    expect(tokens, ['$alice 1']);
    expect(store.completed, isEmpty);
    expect(seen, isEmpty, reason: 'nothing of it is said to the next person');
    expect(hub.hasUnsettled, isFalse, reason: 'the next person may buy');

    // It is still the purchase of the first one, and sent for them.
    await signIn(alice, 2);
    expect(hub.hasUnsettled, isTrue);
    final sending = hub.sendKept();
    await settled();
    expect(tokens.last, '$alice 2');
    await reply(replies.length - 1, right(alice));
    await sending;
    expect(store.completed, ['local-2']);
    expect(hub.hasUnsettled, isFalse);
    expect(opened, 1);
  });

  test('a check that waited for a sign-out is kept', () async {
    await deliver(event(StorePurchaseKind.purchased));
    await deliver(event(StorePurchaseKind.purchased, handle: 'local-2'));
    // Not awaited: the logout request waits for a reply too.
    final signOut = client.auth.signOut(scope: SignOutScope.local);
    await settled();
    await reply(0, right(alice));
    for (final waiting in replies.skip(1)) {
      if (!waiting.isCompleted) waiting.complete(refused);
    }
    await signOut;
    await settled();
    expect(store.completed, isEmpty);
    await signIn(alice, 2);
    expect(hub.hasUnsettled, isTrue);
  });

  test('the session is renewed while the server answers: the answer counts, '
      'the store is told once', () async {
    await deliver(event(StorePurchaseKind.purchased));
    await signIn(alice, 2);
    await reply(0, right(alice));
    expect(tokens, ['$alice 1', '$alice 2'], reason: 'asked again at once');
    expect(hub.hasUnsettled, isTrue);
    await reply(1, right(alice));
    expect(seen.single.verified, isNotNull);
    expect(store.completed, ['local-1']);
    expect(hub.hasUnsettled, isFalse);
    expect(opened, 1);
    expect(account.dropped, greaterThan(0));
  });

  test('a refusal of the token that was just renewed is asked again', () async {
    await deliver(event(StorePurchaseKind.purchased));
    await signIn(alice, 2);
    await reply(0, (status: 401, body: {'error': 'expired'}));
    expect(tokens, ['$alice 1', '$alice 2']);
    await reply(1, right(alice));
    expect(store.completed, ['local-1']);
    expect(opened, 1);
  });

  test('a typed refusal is not lost by a renewal', () async {
    const age = (
      status: 409,
      body: <String, Object?>{'error': 'purchase_age_required'},
    );
    await deliver(event(StorePurchaseKind.purchased));
    await signIn(alice, 2);
    await reply(0, age);
    await reply(1, age);
    expect(seen.single.ageRequired, isTrue);
    expect(hub.ageRequired, isTrue);
  });

  test('renewed again and again: asked twice, kept, and the remembered answer '
      'is dropped', () async {
    await deliver(event(StorePurchaseKind.purchased));
    await signIn(alice, 2);
    await reply(0, right(alice));
    await signIn(alice, 3);
    await reply(1, right(alice));
    expect(tokens, hasLength(2));
    expect(store.completed, isEmpty);
    expect(hub.hasUnsettled, isTrue);
    expect(opened, 0);
    expect(account.dropped, greaterThan(0));
    final sending = hub.sendKept();
    await settled();
    await reply(2, right(alice));
    await sending;
    expect(store.completed, ['local-1']);
  });

  test('an unusable answer without a renewal is not asked again', () async {
    await deliver(event(StorePurchaseKind.purchased));
    await reply(0, right(bob));
    expect(tokens, hasLength(1));
    expect(store.completed, isEmpty);
    expect(hub.hasUnsettled, isTrue);
  });

  test('a renewal to another person asks nothing for them', () async {
    await deliver(event(StorePurchaseKind.purchased));
    await signIn(bob);
    await reply(0, right(alice));
    expect(tokens, ['$alice 1']);
    expect(store.completed, isEmpty);
    expect(opened, 0);
  });
}
