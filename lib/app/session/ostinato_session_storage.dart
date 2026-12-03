import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:motion_account/motion_account.dart'
    show MotionMigratingSessionStorage, motionLegacySessionKey;
import 'package:supabase_flutter/supabase_flutter.dart'
    show LocalStorage, SharedPreferencesLocalStorage;

import 'flutter_secure_value_store.dart';
import 'keychain_session_storage.dart';
import 'session_install_guard.dart';
import 'session_secure_store.dart';

/// Picks the Supabase session store for this launch (OST-058).
///
/// Returns null (= Supabase's own default store, the pre-OST-058 behavior)
/// when the platform has no secure store this app uses, when the Supabase URL
/// is empty, or when the install guard is in any doubt. Otherwise returns
/// Core's loss-free migrating store: Keychain/Keystore-backed primary, the old
/// SharedPreferences record as legacy under the exact same key
/// ([motionLegacySessionKey]).
///
/// [onEvent] receives fixed lowercase codes only, never a session value.
Future<LocalStorage?> createOstinatoSessionStorage({
  required String supabaseUrl,
  SessionSecureStore secureStore = const FlutterSecureValueStore(),
  SessionInstallMarkerStore marker = const SessionInstallMarker(),
  @visibleForTesting bool? secureStorePlatform,
  @visibleForTesting LocalStorage Function(String key)? legacyFactory,
  void Function(String code)? onEvent,
}) async {
  final supported =
      secureStorePlatform ??
      (!kIsWeb && (Platform.isIOS || Platform.isAndroid));
  if (!supported || supabaseUrl.isEmpty) return null;

  final key = motionLegacySessionKey(supabaseUrl);
  final legacy = legacyFactory != null
      ? legacyFactory(key)
      : SharedPreferencesLocalStorage(persistSessionKey: key);
  final primary = KeychainSessionStorage(
    store: secureStore,
    persistSessionKey: key,
  );

  final mode = await SessionInstallGuard(
    marker: marker,
    legacy: legacy,
    primary: primary,
    onEvent: onEvent,
  ).decide();
  if (mode == SessionStorageMode.legacyOnly) return null;

  return MotionMigratingSessionStorage(
    primary: primary,
    legacy: legacy,
    onEvent: onEvent,
  );
}
