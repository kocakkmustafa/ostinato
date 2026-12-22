import '../practice/loop/practice_progress_store.dart';
import '../practice/loop/practice_record_parts.dart' show LessonGeneration;

/// A reset that the account does not know about yet.
enum PendingReset {
  /// Made while syncing was off: it named only this phone, so the learner is
  /// asked before anything in the account is deleted.
  ask,

  /// Made (or confirmed) for the account: the next pull carries it out.
  delete,
}

/// What the service last said about a lesson; [print] is `printOf` of it.
typedef KnownLesson = ({int number, bool deleted, String print});

/// A record that is not sent again until it changes ([print]) or the app
/// knows a newer [format].
typedef SetAside = ({String reason, String print, int format});

/// Reason of a [SetAside]: the account's record is of a format this app does
/// not know. The other reasons are the service's own words.
const String notUnderstood = 'newer_record';

/// Everything syncing keeps beside the three progress files, in
/// `v1_progress_sync.v1.json`. It holds no progress and no request: losing it
/// only turns syncing off (`docs/sync/O2-088-D-phone-sync.md`).
final class ProgressSyncState {
  static const String fileName = 'v1_progress_sync.v1.json';
  static const int format = 1;

  bool on = false;

  /// The last pass that read everything and had nothing left to send.
  DateTime? lastSuccessAt;

  /// The account was read whole since syncing was turned on.
  bool pulled = false;
  PendingReset? reset;

  /// Counts the resets, so that a pass sees one that was made while it ran.
  int resets = 0;

  /// `sync_closed`: do not ask before this time.
  DateTime? closedUntil;

  final Map<String, KnownLesson> known = {};

  /// Lessons whose rows on this phone wait for the learner's answer, with what
  /// the account has.
  final Map<String, LessonGeneration> older = {};
  final Map<String, SetAside> aside = {};

  /// Print of the guest progress that was last added to this account.
  String? guestPrint;

  /// What the last passes did that the learner may want to know: lessons
  /// practised on two phones, and lessons deleted from another one.
  final Set<String> joined = {}, deletedElsewhere = {};

  Map<String, Object?> toJson() => {
    'schemaVersion': format,
    'on': on,
    'lastSuccessAt': lastSuccessAt?.toUtc().toIso8601String(),
    'pulled': pulled,
    'reset': reset?.name,
    'resets': resets,
    'closedUntil': closedUntil?.toUtc().toIso8601String(),
    'known': {
      for (final MapEntry(:key, :value) in known.entries)
        key: [value.number, value.deleted, value.print],
    },
    'older': {
      for (final MapEntry(:key, :value) in older.entries)
        key: [value.number, value.deleted],
    },
    'aside': {
      for (final MapEntry(:key, :value) in aside.entries)
        key: [value.reason, value.print, value.format],
    },
    'guestPrint': guestPrint,
    'joined': [...joined],
    'deletedElsewhere': [...deletedElsewhere],
  };

  /// A file of a newer app throws [NewerSchemaFile]; anything that is not a
  /// state file reads as a new one, which is off.
  factory ProgressSyncState.fromJson(Object? json) {
    if (json is Map<String, dynamic> &&
        isNewerSchema(json['schemaVersion'], format)) {
      throw const NewerSchemaFile();
    }
    try {
      return ProgressSyncState._read(json as Map<String, dynamic>);
    } on FormatException {
      return ProgressSyncState();
    } on TypeError {
      return ProgressSyncState();
    } on RangeError {
      return ProgressSyncState();
    } on ArgumentError {
      return ProgressSyncState();
    }
  }

  ProgressSyncState();

  ProgressSyncState._read(Map<String, dynamic> json) {
    DateTime? time(String key) =>
        json[key] == null ? null : DateTime.parse(json[key] as String);
    Iterable<(String, List<dynamic>)> lists(String key) =>
        (json[key] as Map<String, dynamic>).entries.map(
          (e) => (e.key, e.value as List<dynamic>),
        );
    on = json['on'] as bool;
    lastSuccessAt = time('lastSuccessAt');
    pulled = json['pulled'] as bool;
    reset = json['reset'] == null
        ? null
        : PendingReset.values.byName(json['reset'] as String);
    resets = json['resets'] as int;
    closedUntil = time('closedUntil');
    for (final (id, v) in lists('known')) {
      known[id] = (
        number: v[0] as int,
        deleted: v[1] as bool,
        print: v[2] as String,
      );
    }
    for (final (id, v) in lists('older')) {
      older[id] = (number: v[0] as int, deleted: v[1] as bool);
    }
    for (final (id, v) in lists('aside')) {
      aside[id] = (
        reason: v[0] as String,
        print: v[1] as String,
        format: v[2] as int,
      );
    }
    guestPrint = json['guestPrint'] as String?;
    joined.addAll((json['joined'] as List<dynamic>).cast());
    deletedElsewhere.addAll((json['deletedElsewhere'] as List<dynamic>).cast());
  }
}
