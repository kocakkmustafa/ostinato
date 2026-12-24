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

/// A tiny note about the stored session. It is in one of three states:
///
/// * absent: this install never ran the session store. A vault session is a
///   leftover; a session in the old plain store is an upgrade and is moved.
/// * set: the vault is the authority.
/// * signed out: whatever either store still holds is discarded at launch.
abstract interface class SessionInstallMarkerStore {
  Future<bool> isSet();

  /// The last thing that happened here was a sign-out (O2-058).
  Future<bool> isSignedOut();

  /// Trusts the stores again; ends the signed-out state.
  Future<void> markSet();

  /// Replaces the flag in one step: no moment in between trusts the stores.
  Future<void> markSignedOut();

  /// Forgets everything (absent).
  Future<void> clear();
}

/// A marker that also remembers a sign-in the vault did not take (O2-116).
/// For every decision it counts as absent; it only tells a launch that cannot
/// use the vault that the plain record is a sign-in of this install.
abstract interface class SessionPlainMarkerStore
    implements SessionInstallMarkerStore {
  Future<bool> isPlain();

  /// Ends the signed-out state without trusting the vault.
  Future<void> markPlain();
}

/// The marker as a file in the application support directory. The OS removes
/// it with the app, so a re-install starts without it; it carries no personal
/// data.
final class SessionInstallMarker implements SessionPlainMarkerStore {
  const SessionInstallMarker({this.directory});

  final Directory? directory;

  Future<File> _file() async {
    final root = directory ?? await getApplicationSupportDirectory();
    return File('${root.path}/ostinato.session_install.v1.json');
  }

  static final _set = jsonEncode({'schemaVersion': 1});
  static final _signedOut = jsonEncode({'schemaVersion': 1, 'signedOut': true});
  static final _plain = jsonEncode({'schemaVersion': 1, 'plain': true});

  /// Null when there is no file. Never fails on damaged content.
  Future<String?> _read() async {
    final file = await _file();
    if (!await file.exists()) return null;
    return utf8.decode(await file.readAsBytes(), allowMalformed: true);
  }

  Future<void> _write(String content) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final pending = File('${file.path}.tmp');
    await _put(pending, content);
    await pending.rename(file.path);
  }

  Future<void> _put(File file, String content) =>
      file.writeAsString(content, flush: true);

  @override
  Future<bool> isSet() async => await _read() == _set;

  /// A file with any other content counts as signed out: discarding asks for a
  /// new sign-in, trusting it could bring a session back.
  @override
  Future<bool> isSignedOut() async {
    final content = await _read();
    return content != null && content != _set && content != _plain;
  }

  @override
  Future<bool> isPlain() async => await _read() == _plain;

  @override
  Future<void> markPlain() => _write(_plain);

  @override
  Future<void> markSet() => _write(_set);

  @override
  Future<void> markSignedOut() async {
    try {
      await _write(_signedOut);
    } catch (_) {
      // No room for a second file: empty the marker itself. That needs no
      // space, and an empty marker counts as signed out.
      await _put(await _file(), '');
    }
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
/// (a sign-out replaces it with the signed-out note):
///
/// * marker present: this install already ran the store; Keychain is the
///   authority.
/// * marker absent, old session in the legacy store: an UPGRADE, or a sign-in
///   that followed a sign-out. Delete any leftover Keychain session, write the
///   marker; the legacy session stays and the migration moves it afterwards.
/// * marker absent, no old session: a NEW or RE-install. Delete any leftover
///   Keychain session, then write the marker.
/// * signed out: the last sign-out may not have reached the disk, or a delete
///   failed. Delete what BOTH stores hold; nothing is moved.
///
/// Where a vault delete may reach the disk later than the marker
/// ([vaultIsDurable] is false, Android) two things differ. After a leftover was
/// deleted the marker stays as it was ([markerVouches] is false) and the next
/// launch looks again. And with the marker absent, a vault that holds the very
/// same record as the legacy store is kept and the marker is written: the
/// write of an earlier launch has normally reached the disk by now.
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
    required this.vaultIsDurable,
    this.onEvent,
  });

  final SessionInstallMarkerStore marker;
  final LocalStorage legacy;
  final LocalStorage primary;

  /// A change [primary] has answered is on disk.
  final bool vaultIsDurable;
  final void Function(String code)? onEvent;

  bool _markerVouches = false;
  bool _legacyIsEmpty = false;
  bool _legacyServes = false;

  /// After [decide]: the marker is set. When false although the stores may be
  /// used, the marker has to be settled after the next sign-in.
  bool get markerVouches => _markerVouches;

  /// After [decide]: the legacy store is known to hold nothing.
  bool get legacyIsEmpty => _legacyIsEmpty;

  /// After [decide]: only the vault could not be used, and the legacy store
  /// holds the last sign-in of this install. It may be served without the
  /// vault; the marker stays as it is, so the next launch decides again.
  bool get legacyServes => _legacyServes;

  void _emit(String code) {
    try {
      onEvent?.call(code);
    } catch (_) {
      // A host callback must never change the decision.
    }
  }

  Future<SessionStorageMode> decide() async {
    final bool present;
    final bool signedOut;
    var plain = false;
    try {
      present = await marker.isSet();
      signedOut = !present && await marker.isSignedOut();
      if (marker case final SessionPlainMarkerStore store
          when !present && !signedOut) {
        plain = await store.isPlain();
      }
    } catch (_) {
      _emit('marker_read_failed');
      return SessionStorageMode.legacyOnly;
    }
    if (present) {
      _markerVouches = true;
      return SessionStorageMode.keychain;
    }

    try {
      await legacy.initialize();
    } catch (_) {
      _emit('legacy_unavailable');
      return SessionStorageMode.legacyOnly;
    }
    final String? legacyRecord;
    try {
      // Also a doubt check: an unreadable legacy store means "do not touch
      // anything this launch".
      legacyRecord = await _record(legacy);
      _legacyIsEmpty = legacyRecord == null;
    } catch (_) {
      _emit('legacy_read_failed');
      return SessionStorageMode.legacyOnly;
    }

    // Nothing vouches for the Keychain: a session found there is not to be
    // trusted, unless the legacy store holds the very same one. Delete it
    // before the Keychain is used.
    try {
      await primary.initialize();
    } catch (_) {
      _legacyServes = plain && legacyRecord != null;
      _emit('keychain_unavailable');
      return SessionStorageMode.legacyOnly;
    }
    final bool leftover;
    try {
      final found = await primary.hasAccessToken();
      final same =
          found &&
          !vaultIsDurable &&
          !signedOut &&
          legacyRecord != null &&
          await primary.accessToken() == legacyRecord;
      leftover = found && !same;
      if (!same) await primary.removePersistedSession();
      if (leftover) _emit('stale_keychain_session_removed');
    } catch (_) {
      _legacyServes = plain && legacyRecord != null;
      _emit('keychain_purge_failed');
      return SessionStorageMode.legacyOnly;
    }

    if (signedOut) {
      try {
        await legacy.removePersistedSession();
        _legacyIsEmpty = true;
      } catch (_) {
        _emit('legacy_purge_failed');
        return SessionStorageMode.legacyOnly;
      }
    }
    if (leftover && !vaultIsDurable) return SessionStorageMode.keychain;

    try {
      await marker.markSet();
    } catch (_) {
      _emit('marker_write_failed');
      return SessionStorageMode.legacyOnly;
    }
    _markerVouches = true;
    return SessionStorageMode.keychain;
  }

  static Future<String?> _record(LocalStorage store) async =>
      await store.hasAccessToken() ? await store.accessToken() : null;
}
