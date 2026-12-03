// OST-058: Keychain-backed Supabase session store. No platform code: the
// secure store is an in-memory fake. The sentinel session value must never
// appear in an exception, its text, or its string form.
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/session/keychain_session_storage.dart';
import 'package:ostinato/app/session/session_secure_store.dart';

const _sentinel = 'SENTINEL-SESSION-5d1c';
const _key = 'sb-test-auth-token';

class _FakeStore implements SessionSecureStore {
  final Map<String, String> values = {};
  Object? failRead;
  Object? failWrite;
  Object? failDelete;

  @override
  Future<String?> read(String key) async {
    if (failRead != null) throw failRead!;
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (failWrite != null) throw failWrite!;
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (failDelete != null) throw failDelete!;
    values.remove(key);
  }
}

void main() {
  late _FakeStore store;
  late KeychainSessionStorage storage;

  setUp(() {
    store = _FakeStore();
    storage = KeychainSessionStorage(store: store, persistSessionKey: _key);
  });

  test('round trip under the Supabase key', () async {
    await storage.initialize();
    expect(await storage.hasAccessToken(), isFalse);
    expect(await storage.accessToken(), isNull);

    await storage.persistSession(_sentinel);
    expect(store.values, {_key: _sentinel});
    expect(await storage.hasAccessToken(), isTrue);
    expect(await storage.accessToken(), _sentinel);

    await storage.removePersistedSession();
    expect(store.values, isEmpty);
    expect(await storage.hasAccessToken(), isFalse);
  });

  test('removing a missing record is not an error', () async {
    await storage.removePersistedSession();
    expect(store.values, isEmpty);
  });

  for (final op in <String, Future<void> Function(KeychainSessionStorage)>{
    'read': (s) => s.accessToken(),
    'has': (s) => s.hasAccessToken(),
    'write': (s) => s.persistSession(_sentinel),
    'delete': (s) => s.removePersistedSession(),
  }.entries) {
    test('${op.key} failure: fixed exception, no host error text', () async {
      final failure = StateError('platform said $_sentinel');
      store.failRead = failure;
      store.failWrite = failure;
      store.failDelete = failure;

      Object? caught;
      try {
        await op.value(storage);
      } catch (e) {
        caught = e;
      }
      expect(caught, isA<SessionStoreException>());
      final text = caught.toString();
      expect(text.contains(_sentinel), isFalse);
      expect(text.contains('platform said'), isFalse);
      expect(text, matches(RegExp(r'^SessionStoreException\([a-z]+\)$')));
    });
  }
}
