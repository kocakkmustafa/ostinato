import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:motion_account/motion_account.dart';
import 'package:path_provider/path_provider.dart';

import '../account_data_directory.dart';
import '../account_data_operations.dart';
import '../parental_consent/age_rules.dart';
import 'crash_report_restriction.dart';
import 'stored_crash_report_consent.dart';

/// The yes to crash reports belongs to one signed-in adult (O2-098). It is
/// kept in the folder of that account, so the folder names the owner and the
/// file holds no id. Signing out or changing the account takes it back; a yes
/// never passes to somebody else and does not return with the next sign-in.
/// The yes to the usage events (O2-131) follows the same rules in a file of its
/// own ([fileName]); neither yes counts for the other.
final class AccountCrashReportConsent implements CrashReportChoice {
  AccountCrashReportConsent({
    this.directory,
    this.today = ageToday,
    this.fileName = FileCrashReportConsent.fileName,
  });

  final String fileName;

  /// The support root; null is the app's own.
  final Directory? directory;
  final DateTime Function() today;

  VoidCallback? _look;
  Future<MotionAgeStatus> Function()? _ageStatus;

  /// Whether it has been seen who is signed in, and who that is (null: nobody).
  /// Before that every answer is no: a file alone, for example one that came
  /// back with a backup, does not say who is here.
  bool _known = false;
  String? _owner;

  /// False from a sign-out, an account change or a switch-off on, until a new
  /// yes is stored: a file that could not be deleted then counts for nothing.
  bool _fileCounts = true;

  int _change = 0;

  /// Names the time one yes can last: grows when somebody signs in, signs out,
  /// changes the account or switches the choice off, also when it is switched
  /// on again right after.
  int get term => _term;
  int _term = 0;

  /// Completes when the current [term] is over.
  Future<void> get ended => _ended.future;
  Completer<void> _ended = Completer<void>();

  void _endTerm() {
    _term++;
    _ended.complete();
    _ended = Completer<void>();
  }

  /// Who is signed in, as the folder names it; null: nobody.
  String? get owner => _owner;

  int _writes = 0;
  Future<void> _cleaning = Future<void>.value();

  @visibleForTesting
  Future<void> get cleaned => _cleaning;

  /// Follows the account for the lifetime of the app. [sessionUserId] is the
  /// stored session, also before the server has confirmed it or while it
  /// cannot be reached: then nobody has signed out, and the yes stays.
  void follow({
    required ValueListenable<String?> userId,
    required ValueListenable<MotionIdentityPhase> phase,
    required String? Function() sessionUserId,
    required Future<MotionAgeStatus> Function() ageStatus,
  }) {
    assert(_look == null, 'one account runtime per start');
    _ageStatus = ageStatus;
    final look = _look = () {
      final signedOut = phase.value == MotionIdentityPhase.signedOut;
      final id = signedOut ? null : userId.value ?? sessionUserId();
      if (id != null || signedOut) _settle(id?.toLowerCase());
    };
    userId.addListener(look);
    phase.addListener(look);
    look();
  }

  void _settle(String? id) {
    if (_known && id == _owner) return;
    // The first answer of a start may find what a session that ended while the
    // app was closed, or a stopped clean-up, has left. Later ones are changes,
    // and then the new account starts without a yes as well.
    final keep = _known ? null : id;
    final left = _owner;
    _fileCounts = !_known;
    _known = true;
    _owner = id;
    _change++;
    _endTerm();
    _cleaning = _takeBack(keep: keep, left: left);
  }

  /// [left] is named by itself: its first yes may still be on the way to a
  /// folder that is not there yet.
  Future<void> _takeBack({String? keep, String? left}) async {
    try {
      final root = await _root();
      final ids = {...await localAccountIds(root), ?left}..remove(keep);
      await Future.wait([
        for (final id in ids)
          _in(
            root,
            id,
            (account) => FileCrashReportConsent.clear(account, fileName),
          ),
      ]);
    } on Object {
      // Memory already says no; the next start tries again.
    }
  }

  Future<Directory> _root() async =>
      directory ?? await getApplicationSupportDirectory();

  Future<T> _in<T>(
    Directory root,
    String id,
    Future<T> Function(Directory account) action, {
    bool writing = false,
  }) => AccountDataOperations(
    () async => accountDataDirectory(root, id),
  ).run(action, writing: writing);

  FileCrashReportConsent _file(Directory account) =>
      FileCrashReportConsent(directory: account, name: fileName);

  static const _nothing = (day: null, firstCounted: false);

  /// What is kept beside the yes; nothing without a yes.
  Future<({String? day, bool firstCounted})> notes() async {
    final term = _term;
    final owner = _owner;
    if (owner == null || !await granted()) return _nothing;
    final notes = await _in(
      await _root(),
      owner,
      (account) => _file(account).notes(),
    );
    return _fileCounts && term == _term ? notes : _nothing;
  }

  /// Notes beside the yes of [term] that the first lesson is not counted
  /// again, and keeps [day] or removes it. When that yes is over nothing is
  /// written, not even beside a newer one.
  Future<void> writeDay(String? day, {required int term}) async {
    final owner = _owner;
    if (owner == null || term != _term) return;
    await _in(await _root(), owner, writing: true, (account) async {
      final file = _file(account);
      if (term != _term || !_fileCounts || !await file.granted()) return;
      await file.write(true, day: day, firstCounted: true);
    });
  }

  @override
  Future<bool> granted() async {
    final change = _change;
    final owner = _owner;
    if (owner == null || !_fileCounts) return false;
    try {
      final yes = await _in(
        await _root(),
        owner,
        (account) => _file(account).granted(),
      );
      return yes && _fileCounts && change == _change;
    } on Object {
      return false;
    }
  }

  /// Signed in, 18 or older by the declared birth month, no parental approval
  /// that waits or was refused, no age limit on this device. What cannot be
  /// read is a no.
  @override
  Future<bool> mayGrant() async {
    final change = _change;
    final ask = _ageStatus;
    if (_owner == null || ask == null) return false;
    try {
      if (await deviceIsRestricted(directory: await _root())) return false;
      final age = await ask();
      return change == _change &&
          age.bandOn(today()) == MotionAgeBand.adult &&
          (age.consent == MotionParentalConsent.none ||
              age.consent == MotionParentalConsent.approved);
    } on Object {
      return false;
    }
  }

  @override
  Future<void> write(bool granted) async {
    final change = _change;
    final turn = ++_writes;
    final owner = _owner;
    if (owner == null) throw StateError('Nobody is signed in');
    // Off counts from the tap on, whatever happens to the file.
    if (!granted) {
      _fileCounts = false;
      _endTerm();
    }
    if (granted && !await mayGrant()) {
      throw StateError('Only a signed-in adult can switch this on');
    }
    // Taking it back waits for nobody else's files.
    if (granted) await _cleaning;
    await _in(await _root(), owner, writing: granted, (account) async {
      // Asked inside the queue: a clean-up that a change has started comes
      // after this write, and a later tap wins over an earlier yes. An off is
      // always carried out: the later yes may still fail.
      if (change != _change || (granted && turn != _writes)) {
        throw StateError('The account or the choice has changed');
      }
      final file = _file(account);
      if (granted) return file.write(true);
      await FileCrashReportConsent.clear(account, fileName);
      if (await file.granted()) throw StateError('The choice is still stored');
    });
    if (granted && change == _change && turn == _writes) _fileCounts = true;
  }
}
