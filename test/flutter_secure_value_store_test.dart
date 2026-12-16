// OST-058: the production secure store, against the plugin's own in-memory
// test platform (no device). The session value here is a sentinel.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/session/flutter_secure_value_store.dart';
import 'package:ostinato/app/session/keychain_session_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('read, write, delete, and a missing key reads as null', () async {
    const store = FlutterSecureValueStore();
    expect(await store.read('k'), isNull);
    await store.write('k', 'SENTINEL-SESSION');
    expect(await store.read('k'), 'SENTINEL-SESSION');
    await store.delete('k');
    expect(await store.read('k'), isNull);
    await store.delete('k'); // deleting a missing key is not an error
  });

  test('works under KeychainSessionStorage with the Supabase key', () async {
    final storage = KeychainSessionStorage(
      store: const FlutterSecureValueStore(),
      persistSessionKey: 'sb-test-auth-token',
    );
    expect(await storage.hasAccessToken(), isFalse);
    await storage.persistSession('{"access_token":"SENTINEL-SESSION"}');
    expect(await storage.hasAccessToken(), isTrue);
    expect(await storage.accessToken(), '{"access_token":"SENTINEL-SESSION"}');
    await storage.removePersistedSession();
    expect(await storage.hasAccessToken(), isFalse);
  });

  test('iOS options are ThisDeviceOnly (not in any backup, not synced)', () {
    // A change to a backed-up or synced Keychain class must fail here.
    final ios = FlutterSecureValueStore.defaultStorage.iOptions;
    expect(ios.accessibility, KeychainAccessibility.first_unlock_this_device);
    expect(ios.synchronizable, isFalse);
  });

  test('Android keeps the plugin default resetOnError (deliberate)', () {
    // Security review (OST-058): on a Keystore error the plugin clears its own
    // storage and the person signs in again; with `false` an unrecoverable key
    // would pin the app to the old store forever. A change must be decided.
    final android = FlutterSecureValueStore.defaultStorage.aOptions.toMap();
    expect(android['resetOnError'], 'true');
  });
}
