import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show LocalStorage;

/// Which store the app may use for the Supabase session this launch.
enum SessionStorageMode {
  /// Keychain-backed store, with the one-time loss-free move from the old
  /// store (Core's `MotionMigratingSessionStorage`).
  keychain,

  /// No persistent store this launch (the session lives in memory). Chosen
  /// whenever anything is uncertain: no session is moved, the old one is kept.
  legacyOnly,
}

/// A tiny "this install has run the session store before" flag.
abstract interface class SessionInstallMarkerStore {
  Future<bool> isSet();
  Future<void> markSet();

  /// Forgets the flag, so the next launch purges the Keychain session first.
  Future<void> clear();
}

/// The marker as a file in the application support directory. The OS removes
/// it with the app, so a re-install starts without it; it carries no personal
/// data.
final class SessionInstallMarker implements SessionInstallMarkerStore {
  const SessionInstallMarker({this.directory});

  final Directory? directory;

  Future<File> _file() async {
    final root = directory ?? await getApplicationSupportDirectory();
    return File('${root.path}/ostinato.session_install.v1.json');
  }

  @override
  Future<bool> isSet() async => (await _file()).exists();

  @override
  Future<void> markSet() async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final pending = File('${file.path}.tmp');
    await pending.writeAsString(jsonEncode({'schemaVersion': 1}), flush: true);
    await pending.rename(file.path);
  }

  @override
  Future<void> clear() async {
    final file = await _file();
    if (await file.exists()) await file.delete();
  }
}

/// Decides, once per launch and BEFORE the Keychain store is used, whether a
/// session found in the Keychain may be trusted.
///
/// iOS keeps Keychain items when the app is deleted, so a re-install can find
/// the previous install's session. The install marker tells the cases apart
/// (it is also taken away when a sign-out could not delete the session, which
/// then counts as a leftover too):
///
/// * marker present: this install already ran the store; Keychain is the
///   authority.
/// * marker absent, old session in the legacy store: an UPGRADE. Delete any
///   leftover Keychain session (this build never ran here, so it is the previous
///   install's), write the marker; the legacy session stays and the migration
///   moves it afterwards.
/// * marker absent, no old session: a NEW or RE-install. Delete any leftover
///   Keychain session, then write the marker.
///
/// Every failure or doubt (unreadable marker/legacy, purge or marker write
/// failing) answers [SessionStorageMode.legacyOnly]: no session is moved, the
/// legacy one is kept, and the next launch decides again. [onEvent] receives
/// fixed lowercase codes only, never a value; a throwing callback is ignored.
final class SessionInstallGuard {
  SessionInstallGuard({
    required this.marker,
    required this.legacy,
    required this.primary,
    this.onEvent,
  });

  final SessionInstallMarkerStore marker;
  final LocalStorage legacy;
  final LocalStorage primary;
  final void Function(String code)? onEvent;

  void _emit(String code) {
    try {
      onEvent?.call(code);
    } catch (_) {
      // A host callback must never change the decision.
    }
  }

  Future<SessionStorageMode> decide() async {
    final bool present;
    try {
      present = await marker.isSet();
    } catch (_) {
      _emit('marker_read_failed');
      return SessionStorageMode.legacyOnly;
    }
    if (present) return SessionStorageMode.keychain;

    try {
      await legacy.initialize();
    } catch (_) {
      _emit('legacy_unavailable');
      return SessionStorageMode.legacyOnly;
    }
    try {
      // Only a doubt check: an unreadable legacy store means "do not touch
      // anything this launch". Whether it holds a session no longer matters.
      await legacy.hasAccessToken();
    } catch (_) {
      _emit('legacy_read_failed');
      return SessionStorageMode.legacyOnly;
    }

    // The marker is absent, so this build never ran in this install (or its last
    // sign-out could not delete the session): a Keychain session found now is
    // not to be trusted, whether this is an upgrade
    // (the old session sits in the legacy store and is moved afterwards) or a
    // new/re-install. Delete it before the Keychain is used.
    try {
      await primary.initialize();
    } catch (_) {
      _emit('keychain_unavailable');
      return SessionStorageMode.legacyOnly;
    }
    try {
      final leftover = await primary.hasAccessToken();
      await primary.removePersistedSession();
      if (leftover) _emit('stale_keychain_session_removed');
    } catch (_) {
      _emit('keychain_purge_failed');
      return SessionStorageMode.legacyOnly;
    }

    try {
      await marker.markSet();
    } catch (_) {
      _emit('marker_write_failed');
      return SessionStorageMode.legacyOnly;
    }
    return SessionStorageMode.keychain;
  }
}
