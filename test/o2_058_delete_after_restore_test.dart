// Account deletion after the stored session was put in place a second time
// (O2-058). The SDK does this at every start with a stored session: a new
// Session object, same person, same token, no Auth event.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/account_delete_fixture.dart';

String _record(String id, String token) => jsonEncode({
  'access_token': token,
  'refresh_token': 'local-refresh',
  'token_type': 'bearer',
  'expires_in': 3600,
  'expires_at': 4102444800,
  'user': {
    'id': id,
    'aud': 'authenticated',
    'created_at': '2026-09-24T00:00:00Z',
    'app_metadata': <String, Object>{},
  },
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AccountDeleteFixture h;

  setUp(() async {
    h = await AccountDeleteFixture.create();
    await h.seedFiles();
  });
  tearDown(() => h.close());

  Future<void> restore(String id, String token) async {
    final before = h.client.auth.currentSession;
    await h.client.auth.recoverSession(_record(id, token));
    await Future<void>.delayed(Duration.zero);
    expect(identical(h.client.auth.currentSession, before), isFalse);
  }

  Matcher refused() => throwsA(
    isA<StateError>().having(
      (e) => e.message,
      'message',
      'Account page ownership has changed',
    ),
  );

  test('the account can be deleted once the new session is verified', () async {
    await restore(aliceUuid, 'A-session1');
    await h.runtime.refreshIdentity();
    expect(h.runtime.isCurrentSessionVerified, isTrue);

    await h.pageClient().deleteCommonAccount(afterRemoteDelete: h.clearLocal);

    expect(h.transport.deleteCalls, 1);
    expect(h.transport.deleteAuthorization, 'Bearer A-session1');
    final kept = [
      for (final f in h.root.listSync(recursive: true))
        if (f is File && f.path.endsWith('.txt')) await f.readAsString(),
    ];
    expect(kept, unorderedEquals([bobUuid, 'guest-preserved']));
  });

  test('nothing is deleted before the new session is verified', () async {
    final page = h.pageClient();
    await restore(aliceUuid, 'A-session1');
    expect(h.runtime.isCurrentSessionVerified, isFalse);
    await expectLater(page.deleteCommonAccount(), refused());
    await expectLater(h.pageClient().deleteCommonAccount(), refused());
    expect(h.transport.deleteCalls, 0);
  });

  test('a token no event has carried is still refused', () async {
    await restore(aliceUuid, 'A-session-other');
    await h.runtime.refreshIdentity();
    expect(h.runtime.isCurrentSessionVerified, isTrue);
    await expectLater(h.pageClient().deleteCommonAccount(), refused());
    expect(h.transport.deleteCalls, 0);
  });

  test("another person's session never spends an open page", () async {
    final page = h.pageClient();
    await restore(bobUuid, 'B-session1');
    await h.runtime.refreshIdentity();
    expect(h.runtime.userId.value, bobUuid);
    await expectLater(page.deleteCommonAccount(), refused());
    expect(h.transport.deleteCalls, 0);
  });
}
